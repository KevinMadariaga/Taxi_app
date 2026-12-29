import 'dart:async';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/data/services/location/mock_location_detector.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Canales de la notificación fija del GPS. Los ids no se cambian: ya existen
/// en los teléfonos.
Future<void> createTrackingNotificationChannels() async {
  final android = FlutterLocalNotificationsPlugin()
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'location_channel',
      'Ubicación en segundo plano',
      description: 'Notificación para servicios de ubicación en segundo plano',
      importance: Importance.high,
    ),
  );
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'tracking_channel',
      'Tracking en segundo plano',
      description: 'Notificación para el tracking en segundo plano',
      importance: Importance.high,
    ),
  );
}

/// GPS del conductor durante un viaje. Cada punto va a [positions], para su
/// propio mapa; a la base, que es lo que ve el cliente, solo uno cada
/// [sendInterval].
class DriverTrackingService {
  DriverTrackingService({
    required this.tripId,
    required TripFirestoreService trips,
    DeviceLocationService? device,
    DateTime Function()? now,
  }) : _trips = trips,
       _device = device ?? DeviceLocationService(),
       _now = now ?? DateTime.now;

  final String tripId;
  final TripFirestoreService _trips;
  final DeviceLocationService _device;
  final DateTime Function() _now;

  /// Un vehículo no supera esto (180 km/h): más rápido es un salto del GPS.
  static const double _maxMetersPerSecond = 50;

  /// Con menos precisión que esta, el punto puede caer en otra calle.
  static const double _maxAccuracyMeters = 30;

  static const int _distanceFilterMeters = 15;
  static const Duration _interval = Duration(seconds: 10);

  /// Cada cuánto se guarda la posición mientras va a recoger al cliente. Cada
  /// envío es una escritura, la lectura del cliente y una función.
  ///
  /// Entre un punto y otro el mapa del cliente mueve el vehículo por la calle:
  /// si se alarga, subir también los límites de salto de `DriverMovement`, o lo
  /// teletransporta.
  @visibleForTesting
  static const Duration sendInterval = Duration(seconds: 30);

  /// Lo mismo hacia el destino (si cambia, también `_onBoardInterval` de
  /// `ClientTripViewModel`): solo mueve la barra de la pantalla bloqueada
  /// del cliente. Con la app abierta su mapa usa el GPS de su propio teléfono.
  @visibleForTesting
  static const Duration onBoardSendInterval = Duration(seconds: 60);

  /// Los de un cliente con una versión vieja, que no lee `vivo/posicion`: su
  /// mapa trata un hueco de 25 s como un salto. Detenido se repite el punto,
  /// para que el hueco no llegue a formarse.
  static const Duration _oldClientInterval = Duration(seconds: 5);
  static const Duration _oldClientKeepAlive = Duration(seconds: 20);

  /// Quieto no llegan puntos del GPS: sin esto, el último tramo antes de un
  /// semáforo quedaría sin enviar.
  static const Duration _dueCheck = Duration(seconds: 5);

  StreamSubscription<Position>? _subscription;
  Timer? _dueTimer;
  Position? _last;
  Position? _lastSent;
  DateTime? _lastSentAt;
  bool _onBoard = false;

  final _positions = StreamController<Coordinates>.broadcast();

  /// Cada punto aceptado del GPS, sin pasar por la base.
  Stream<Coordinates> get positions => _positions.stream;

  bool get isTracking => _subscription != null;

  /// Más de 200 m y más rápido de lo posible. Se mide con el tiempo: solo con
  /// la distancia, perder la señal un momento dejaba todos los puntos
  /// siguientes descartados y el cliente veía el vehículo quieto.
  @visibleForTesting
  static bool isGpsJump(Position from, Position to) {
    final meters = _meters(from, to);
    final seconds =
        to.timestamp.difference(from.timestamp).inMilliseconds / 1000;
    return meters > 200 && meters > seconds * _maxMetersPerSecond;
  }

  static double _meters(Position a, Position b) => Geolocator.distanceBetween(
    a.latitude,
    a.longitude,
    b.latitude,
    b.longitude,
  );

  /// Envía un punto ya y sigue escuchando el GPS. Lanza si está apagado o
  /// falta el permiso.
  ///
  /// Funciona también con la pantalla apagada o con otra app delante.
  /// [onBoard]: ya van hacia el destino. Si estaba encendido solo cambia el
  /// ritmo: reiniciar el GPS en segundo plano no siempre lo permite el sistema.
  Future<void> start({bool onBoard = false}) async {
    _onBoard = onBoard;
    if (isTracking) return;
    // Sin red el envío no termina, y el GPS tiene que arrancar igual.
    await sendCurrent().timeout(const Duration(seconds: 20), onTimeout: () {});

    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
      throw Exception('Activa el GPS para continuar');
    }
    if (!await _device.requestPermission()) {
      throw Exception('No se tienen permisos de ubicación');
    }

    _subscription = Geolocator.getPositionStream(
      locationSettings: _settings(),
    ).listen(_onPosition, onError: _onError);
    _dueTimer?.cancel();
    _dueTimer = Timer.periodic(_dueCheck, (_) => _sendIfDue());
  }

  LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        intervalDuration: _interval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Ride - Tracking activo',
          notificationText: 'Compartiendo tu ubicación en tiempo real.',
          enableWakeLock: true,
          // Sin esto usa el ícono de la app, y Android solo toma su silueta:
          // salía una mancha blanca.
          notificationIcon: AndroidResource(
            name: 'ic_notification',
            defType: 'drawable',
          ),
          color: Color(0xFFFF8A00),
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // Sin declararlo, iOS pausa el GPS al pasar a segundo plano aunque el
      // stream siga vivo. El permiso "Siempre" se pide antes del viaje.
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: _distanceFilterMeters,
    );
  }

  void _onPosition(Position position) {
    if (position.accuracy > _maxAccuracyMeters) return;
    final previous = _last;
    if (previous != null && isGpsJump(previous, position)) return;

    _last = position;
    MockLocationDetector.instance.check(position, origin: 'tracking');
    _emit(position);
    _sendIfDue();
  }

  /// Un error del stream es definitivo: se limpia todo para que la próxima
  /// llamada a [start] pueda volver a intentarlo.
  void _onError(Object error, StackTrace stackTrace) {
    ErrorReporter.report(
      error,
      stackTrace,
      reason: 'DriverTrackingService: GPS',
    );
    unawaited(stop());
  }

  void _sendIfDue() {
    final position = _last;
    if (position == null) return;
    final live = _trips.hasLivePosition(tripId);
    final sent = _lastSent;
    final still = sent != null && _meters(sent, position) < 1;
    if (live && still) return;
    final interval = live
        ? (_onBoard ? onBoardSendInterval : sendInterval)
        : (still ? _oldClientKeepAlive : _oldClientInterval);
    final sentAt = _lastSentAt;
    if (sentAt != null && _now().difference(sentAt) < interval) return;
    unawaited(_send(position));
  }

  void _emit(Position position) =>
      _positions.add(Coordinates(position.latitude, position.longitude));

  /// Un solo punto, sin esperar al próximo movimiento.
  Future<void> sendCurrent() async {
    final position = await _device.readPosition();
    if (position == null) return;
    _last = position;
    MockLocationDetector.instance.check(position, origin: 'lectura puntual');
    _emit(position);
    await _send(position);
  }

  /// Un envío que falla no corta los siguientes.
  Future<void> _send(Position position) async {
    // Antes de escribir: sin red no termina, y se encolaría uno por revisión.
    _lastSent = position;
    _lastSentAt = _now();
    try {
      await _trips.updateDriverPosition(
        tripId,
        Coordinates(position.latitude, position.longitude),
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'DriverTrackingService: enviar');
    }
  }

  /// Un punto que no viene del GPS: simula recorridos en pruebas.
  Future<void> sendPosition(Coordinates position) {
    _positions.add(position);
    return _trips.updateDriverPosition(tripId, position);
  }

  Future<void> stop() async {
    _dueTimer?.cancel();
    _dueTimer = null;
    final subscription = _subscription;
    _subscription = null;
    _lastSent = null;
    _lastSentAt = null;
    await subscription?.cancel();
  }
}
