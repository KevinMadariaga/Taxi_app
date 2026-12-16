import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/helpers/permisos_helper.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:taxi_app/core/services/detector_ubicacion_simulada.dart';
import 'package:taxi_app/core/services/firebase_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';

Future<void> initializeTrackingNotificationChannel() async {
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'tracking_channel', // id
    'Tracking en segundo plano', // name
    description: 'Notificación para el tracking en segundo plano',
    importance: Importance.high,
  );

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);
}

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

Future<void> initializeLocationNotificationChannel() async {
  const AndroidNotificationChannel channel = AndroidNotificationChannel(
    'location_channel', // id
    'Ubicación en segundo plano', // name
    description: 'Notificación para servicios de ubicación en segundo plano',
    importance: Importance.high,
  );

  await flutterLocalNotificationsPlugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.createNotificationChannel(channel);
}

/// Servicio centralizado para tracking GPS con las siguientes responsabilidades:
/// - Escuchar GPS en tiempo real
/// - Enviar ubicación automáticamente a Firebase
/// - Detener tracking y liberar recursos
class TrackingService {
  final FirebaseService _firebaseService;

  static const _loggerName = 'TrackingService';

  /// Un vehículo no supera esto (180 km/h): más rápido es un salto del GPS.
  static const double _maxMetrosPorSegundo = 50;

  /// Más de 200 m y más rápido de lo posible. Se mide con el tiempo: solo con
  /// la distancia, perder la señal un momento dejaba todos los puntos
  /// siguientes descartados y el cliente veía el vehículo quieto.
  @visibleForTesting
  static bool esSaltoGps(Position anterior, Position nueva) {
    final metros = Geolocator.distanceBetween(
      anterior.latitude,
      anterior.longitude,
      nueva.latitude,
      nueva.longitude,
    );
    final segundos =
        nueva.timestamp.difference(anterior.timestamp).inMilliseconds / 1000;
    return metros > 200 && metros > segundos * _maxMetrosPorSegundo;
  }

  StreamSubscription<Position>? _positionSubscription;
  Position? _lastPosition;
  Position? _lastSentPosition;
  bool _isTracking = false;

  DateTime? _lastSentTime;

  /// Reenvía la última posición conocida si no hubo escritura reciente —
  /// con el conductor detenido (semáforo, tráfico), `distanceFilter: 15`
  /// hace que el stream de GPS no emita NADA nuevo, así que
  /// `conductor.lastUpdated` envejece. El motor de animación del cliente
  /// (`conductor_movement_simulator.dart`, `_largeGapDuration = 25s`) trata
  /// un hueco así como un salto grande y TELETRANSPORTA el marcador en vez
  /// de moverlo — este latido evita que el hueco llegue a formarse.
  Timer? _keepAliveTimer;
  static const _keepAliveCheckInterval = Duration(seconds: 15);
  static const _keepAliveThreshold = Duration(seconds: 20);

  TrackingService({FirebaseService? firebaseService})
    : _firebaseService = firebaseService ?? FirebaseService();

  /// Indica si el tracking está activo.
  bool get isTracking => _isTracking;

  /// Última posición conocida.
  Position? get lastPosition => _lastPosition;

  // ============================================================================
  // ESCUCHAR GPS
  // ============================================================================
  /// Inicia el tracking de ubicación GPS en tiempo real.
  ///
  /// [onLocationUpdate] - Callback opcional que se ejecuta cada vez que hay una nueva ubicación.
  /// [distanceFilter] - Distancia mínima en metros para enviar actualización (default: 15m).
  /// [timeInterval] - Intervalo mínimo en segundos para actualizaciones (default: 10s).
  ///
  /// Retorna `true` si el tracking se inició correctamente, `false` si ya estaba activo.
  Future<bool> iniciarEscuchaGPS({
    Function(Position)? onLocationUpdate,
    double distanceFilter = 15.0,
    int timeInterval = 10,
    // When true, skip interactive permission requests (useful for background isolates).
    bool skipPermissionRequest = false,
    // Cuando es `true` se piden actualizaciones en segundo plano: en iOS con
    // `AppleSettings` y en Android con la notificación fija "Tracking activo"
    // (ver más abajo). Debe
    // ser opt-in: solo el conductor en viaje lo necesita — pedirlo también
    // para el cliente o para el conductor fuera de viaje sería innecesario
    // y drena batería sin ningún consumidor esperando esos puntos.
    bool allowBackground = false,
  }) async {
    if (_isTracking) {
      developer.log(
        '⚠️ TrackingService: El tracking ya está activo.',
        name: _loggerName,
        level: 900,
      );
      return false;
    }

    // ✔ VERIFICAR SI EL GPS ESTA ACTIVADO
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

    if (!serviceEnabled) {
      if (!skipPermissionRequest) {
        await Geolocator.openLocationSettings();
      }
      throw Exception("Activa el GPS para continuar");
    }

    // Verificar permisos de ubicación (omitimos en background isolates)
    if (!skipPermissionRequest) {
      final hasPermission = await PermissionsHelper.requestLocationPermission();
      if (!hasPermission) {
        throw Exception('No se tienen permisos de ubicación');
      }
    }

    // Configuración de precisión para tracking en tiempo real
    // Preferir configuración con servicio en primer plano en Android para mantener tracking si la app pasa a background (ej: al abrir Google Maps externo).
    final LocationSettings locationSettings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter.toInt(),
        intervalDuration: Duration(seconds: timeInterval),
        foregroundNotificationConfig: allowBackground
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Ride - Tracking activo',
                notificationText: 'Compartiendo tu ubicación en tiempo real.',
                enableWakeLock: true,
              )
            : null,
      );
    } else if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        allowBackground) {
      // Sin esto, iOS pausaba las actualizaciones de GPS al pasar a segundo
      // plano aunque el stream de Geolocator siguiera vivo — el
      // `LocationSettings` genérico de la rama de abajo no declara nada de
      // background. `UIBackgroundModes: location` ya está en `Info.plist`,
      // y el permiso "Siempre" ya se pide antes de empezar el viaje (ver
      // `InicioConductorView._ensureBackgroundLocationForTrip`); esto solo
      // le pide al SDK que use esa autorización.
      locationSettings = AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter.toInt(),
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    } else {
      locationSettings = LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: distanceFilter.toInt(),
      );
    }

    try {
      _positionSubscription =
          Geolocator.getPositionStream(
            locationSettings: locationSettings,
          ).listen(
            (Position position) {
              // FILTRO DE PRECISIÓN GPS
              if (position.accuracy > 30) {
                developer.log(
                  "⚠️ Ubicación descartada por baja precisión (${position.accuracy}m)",
                  name: _loggerName,
                );
                return;
              }

              // NUEVO: FILTRO DE SALTO GPS
              final anterior = _lastPosition;
              if (anterior != null && esSaltoGps(anterior, position)) {
                developer.log('⚠️ Salto GPS descartado', name: _loggerName);
                return;
              }

              _lastPosition = position;
              DetectorUbicacionSimulada.instance.revisar(
                position,
                origen: 'tracking',
              );

              onLocationUpdate?.call(position);
            },
            onError: (error, stackTrace) {
              developer.log(
                '❌ Error en tracking GPS: $error',
                name: _loggerName,
                level: 1000,
              );
              FirebaseCrashlytics.instance.recordError(
                error,
                stackTrace,
                reason: 'TrackingService: GPS stream error',
              );
              // Antes esto solo logueaba: `_isTracking` se quedaba en `true`
              // con la suscripción ya muerta, así que `iniciarEscuchaGPS`
              // (guard de arriba) jamás volvía a intentar, y el keepalive de
              // abajo seguía reenviando `_lastSentPosition` con
              // `updatedAt` fresco — el cliente veía al conductor "vivo" en
              // un punto congelado (auditoría de bugs). Un stream error de
              // Geolocator es terminal: se limpia el estado para que la
              // próxima llamada a `iniciarEscuchaGPS` pueda reintentar en
              // vez de quedar bloqueada para siempre.
              _keepAliveTimer?.cancel();
              _keepAliveTimer = null;
              _positionSubscription = null;
              _isTracking = false;
              _lastSentPosition = null;
              _lastSentTime = null;
            },
          );

      _isTracking = true;
      developer.log(
        '✅ TrackingService: Escucha GPS iniciada.',
        name: _loggerName,
        level: 800,
      );
      return true;
    } catch (e, st) {
      developer.log(
        '❌ Error al iniciar tracking GPS: $e',
        name: _loggerName,
        level: 1000,
      );
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: 'TrackingService: fallo al iniciar tracking GPS',
      );
      return false;
    }
  }

  /// Obtiene la ubicación actual una sola vez (sin streaming).
  ///
  /// Útil para obtener la posición inicial sin iniciar el tracking continuo.
  Future<Position?> obtenerUbicacionActual() async {
    try {
      // By default, request permission; callers can ensure permissions were
      // already granted and avoid calling this method in background isolates.
      final hasPermission = await PermissionsHelper.requestLocationPermission();
      if (!hasPermission) {
        throw Exception('No se tienen permisos de ubicación');
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          // Sin señal no respondía nunca, y el envío no llegaba a arrancar.
          timeLimit: Duration(seconds: 15),
        ),
      );

      _lastPosition = position;
      DetectorUbicacionSimulada.instance.revisar(
        position,
        origen: 'lectura puntual',
      );
      return position;
    } catch (e) {
      developer.log(
        '❌ Error al obtener ubicación actual: $e',
        name: _loggerName,
        level: 1000,
      );
      return null;
    }
  }

  // ============================================================================
  // ENVIAR UBICACIÓN
  // ============================================================================
  /// Inicia tracking GPS y envía automáticamente la ubicación a Firebase.
  ///
  /// [userId] - ID del usuario (conductor o cliente).
  /// [userType] - Tipo de usuario: 'conductor' o 'cliente'.
  /// [solicitudId] - ID de la solicitud activa (opcional, para actualizar ubicación en solicitud).
  /// [distanceFilter] - Distancia mínima para enviar actualización (default: 15m).
  /// [timeInterval] - Intervalo mínimo de actualización (default: 10s).
  Future<bool> iniciarTrackingConEnvio({
    required String userId,
    required String userType,
    String? solicitudId,
    double distanceFilter = 15.0,
    int timeInterval = 10,

    /// Optional callback invoked on every new Position received by the GPS stream.
    /// Use this to update UI markers without waiting for Firestore roundtrips.
    Function(Position)? onLocationUpdate,
    // When true, skip interactive permission requests (useful for background isolates).
    bool skipPermissionRequest = false,
    // Ver `iniciarEscuchaGPS` — opt-in, solo para el conductor en viaje.
    bool allowBackground = false,
  }) async {
    // Send one immediate point so background mode persists location quickly
    // even when the user is not moving.
    Position? initial;
    if (skipPermissionRequest) {
      try {
        initial = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
          ),
        );
      } catch (e) {
        initial = null;
      }
    } else {
      final pos = await obtenerUbicacionActual();
      initial = pos;
    }
    if (initial != null) {
      try {
        await enviarUbicacion(
          userId: userId,
          userType: userType,
          position: initial,
          solicitudId: solicitudId,
        );
        _lastSentPosition = initial;
        _lastSentTime = DateTime.now();
        try {
          // Notify caller immediately about initial position
          onLocationUpdate?.call(initial);
        } catch (e, st) {
          ErrorReporter.report(e, st, reason: 'tracking_service');
        }
      } catch (e) {
        developer.log(
          "❌ Error enviando ubicación inicial: $e",
          name: _loggerName,
        );
      }
    }

    _startKeepAlive(
      userId: userId,
      userType: userType,
      solicitudId: solicitudId,
    );

    return await iniciarEscuchaGPS(
      distanceFilter: distanceFilter,
      timeInterval: timeInterval,
      skipPermissionRequest: skipPermissionRequest,
      allowBackground: allowBackground,
      onLocationUpdate: (position) async {
        // NUEVO: evitar enviar si no se movió realmente
        if (_lastSentPosition != null) {
          final distancia = Geolocator.distanceBetween(
            _lastSentPosition!.latitude,
            _lastSentPosition!.longitude,
            position.latitude,
            position.longitude,
          );

          if (distancia < 1) {
            return;
          }
        }

        // CONTROL DE FRECUENCIA
        if (_lastSentTime != null &&
            DateTime.now().difference(_lastSentTime!).inSeconds < 5) {
          return;
        }

        try {
          await enviarUbicacion(
            userId: userId,
            userType: userType,
            position: position,
            solicitudId: solicitudId,
          );

          _lastSentPosition = position;
          _lastSentTime = DateTime.now();
          try {
            // Notify caller after successful send to firebase (best-effort)
            onLocationUpdate?.call(position);
          } catch (e, st) {
            ErrorReporter.report(e, st, reason: 'tracking_service');
          }
        } catch (e) {
          developer.log(
            "❌ Error enviando ubicación (reintentará): $e",
            name: _loggerName,
          );
        }
      },
    );
  }

  /// Envía la ubicación actual a Firebase.
  ///
  /// [userId] - ID del usuario.
  /// [userType] - 'conductor' o 'cliente'.
  /// [position] - Posición a enviar (si es null, usa la última conocida).
  /// [solicitudId] - ID de solicitud activa (opcional).
  Future<void> enviarUbicacion({
    required String userId,
    required String userType,
    Position? position,
    String? solicitudId,
  }) async {
    final ubicacion = position ?? _lastPosition;
    if (ubicacion == null) {
      developer.log(
        '⚠️ No hay ubicación disponible para enviar.',
        name: _loggerName,
        level: 900,
      );
      return;
    }

    final latLng = LatLng(ubicacion.latitude, ubicacion.longitude);

    try {
      if (userType == 'conductor') {
        // Regla de tracking: la ubicación GPS del conductor se persiste solo en
        // la solicitud activa, nunca en el documento de usuario.
        if (solicitudId == null || solicitudId.trim().isEmpty) {
          developer.log(
            '⚠️ solicitudId ausente: se omite persistencia GPS del conductor fuera de solicitudes.',
            name: _loggerName,
            level: 900,
          );
          return;
        }

        await _firebaseService.actualizarUbicacionConductorEnSolicitud(
          solicitudId: solicitudId,
          position: latLng,
        );
      } else if (userType == 'cliente') {
        await _firebaseService.guardarUbicacionCliente(
          clienteId: userId,
          position: latLng,
        );
      }

      developer.log(
        '📍 Ubicación enviada: ${latLng.latitude}, ${latLng.longitude}',
        name: _loggerName,
        level: 800,
      );
    } catch (e, st) {
      developer.log(
        '❌ Error al enviar ubicación: $e',
        name: _loggerName,
        level: 1000,
      );
      FirebaseCrashlytics.instance.recordError(
        e,
        st,
        reason: 'TrackingService: fallo al enviar ubicación a Firestore',
      );
    }
  }

  /// Arranca (o reinicia) el latido de `_keepAliveThreshold`. Ver el
  /// comentario de `_keepAliveTimer` para el porqué.
  void _startKeepAlive({
    required String userId,
    required String userType,
    String? solicitudId,
  }) {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = Timer.periodic(_keepAliveCheckInterval, (_) async {
      if (!_isTracking) return;
      final lastSent = _lastSentTime;
      if (lastSent == null) return;
      if (DateTime.now().difference(lastSent) < _keepAliveThreshold) return;
      final posicion = _lastSentPosition ?? _lastPosition;
      if (posicion == null) return;
      try {
        await enviarUbicacion(
          userId: userId,
          userType: userType,
          position: posicion,
          solicitudId: solicitudId,
        );
        _lastSentPosition = posicion;
        _lastSentTime = DateTime.now();
      } catch (e) {
        developer.log(
          '❌ Error en latido de keepalive (reintentará): $e',
          name: _loggerName,
        );
      }
    });
  }

  // ============================================================================
  // DETENER TRACKING
  // ============================================================================
  /// Detiene el tracking GPS y libera recursos.
  ///
  /// Cancela la suscripción al stream de posiciones y marca el tracking como inactivo.
  Future<void> detenerTracking() async {
    // Cancela el keepalive siempre, incluso si `_isTracking` ya era `false`
    // (p. ej. `iniciarEscuchaGPS` todavía no terminó de arrancar cuando se
    // llamó a esto) — sin esto, el timer podía sobrevivir a la parada.
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;

    if (!_isTracking) {
      developer.log(
        '⚠️ TrackingService: El tracking ya está detenido.',
        name: _loggerName,
        level: 900,
      );
      return;
    }

    await _positionSubscription?.cancel();
    _positionSubscription = null;
    _isTracking = false;
    _lastSentPosition = null;
    _lastSentTime = null;

    developer.log(
      '🛑 TrackingService: Tracking detenido.',
      name: _loggerName,
      level: 800,
    );
  }

  /// Limpia completamente el servicio, deteniendo tracking y eliminando referencias.
  ///
  /// Debe llamarse cuando el servicio ya no se va a usar (ej: dispose de un ViewModel).
  Future<void> dispose() async {
    await detenerTracking();
    _lastPosition = null;
    developer.log(
      ' TrackingService: Recursos liberados.',
      name: _loggerName,
      level: 800,
    );
  }

  // ============================================================================
  // UTILIDADES
  // ============================================================================
  /// Calcula la distancia en metros entre dos posiciones.
  double calcularDistancia(LatLng start, LatLng end) {
    return Geolocator.distanceBetween(
      start.latitude,
      start.longitude,
      end.latitude,
      end.longitude,
    );
  }

  /// Verifica si el usuario se ha movido significativamente desde una posición anterior.
  ///
  /// [previousPosition] - Posición anterior.
  /// [umbral] - Distancia mínima en metros para considerar movimiento (default: 10m).
  bool haMovidoSignificativamente({
    required LatLng previousPosition,
    double umbral = 10.0,
  }) {
    if (_lastPosition == null) return false;

    final currentLatLng = LatLng(
      _lastPosition!.latitude,
      _lastPosition!.longitude,
    );
    final distancia = calcularDistancia(previousPosition, currentLatLng);

    return distancia >= umbral;
  }
}
