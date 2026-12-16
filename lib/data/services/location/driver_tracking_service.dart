import 'dart:async';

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

/// GPS del conductor durante un viaje: escucha el teléfono y guarda cada punto
/// en la solicitud, que es lo que el cliente ve en su mapa.
class DriverTrackingService {
  DriverTrackingService({
    required this.tripId,
    required TripFirestoreService trips,
    DeviceLocationService? device,
  }) : _trips = trips,
       _device = device ?? DeviceLocationService();

  final String tripId;
  final TripFirestoreService _trips;
  final DeviceLocationService _device;

  /// Un vehículo no supera esto (180 km/h): más rápido es un salto del GPS.
  static const double _maxMetersPerSecond = 50;

  /// Con menos precisión que esta, el punto puede caer en otra calle.
  static const double _maxAccuracyMeters = 30;

  static const int _distanceFilterMeters = 15;
  static const Duration _interval = Duration(seconds: 10);
  static const Duration _minBetweenSends = Duration(seconds: 5);

  /// Con el conductor detenido (semáforo, tráfico) el filtro de distancia no
  /// deja pasar nada y `conductor.lastUpdated` envejece: el cliente trata un
  /// hueco de 25 s como un salto y teletransporta el vehículo. Se reenvía la
  /// última posición para que el hueco no llegue a formarse.
  static const Duration _keepAliveCheck = Duration(seconds: 15);
  static const Duration _keepAliveAfter = Duration(seconds: 20);

  StreamSubscription<Position>? _subscription;
  Timer? _keepAlive;
  Position? _last;
  Position? _lastSent;
  DateTime? _lastSentAt;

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

  /// Envía un punto ya y sigue con cada movimiento. Lanza si el GPS está
  /// apagado o falta el permiso.
  ///
  /// [background]: también con la pantalla apagada o con otra app delante.
  /// Solo hasta recoger al cliente: pedirlo de más gasta batería sin que nadie
  /// espere esos puntos.
  Future<void> start({required bool background}) async {
    if (isTracking) return;
    await sendCurrent();

    if (!await Geolocator.isLocationServiceEnabled()) {
      await Geolocator.openLocationSettings();
      throw Exception('Activa el GPS para continuar');
    }
    if (!await _device.requestPermission()) {
      throw Exception('No se tienen permisos de ubicación');
    }

    _subscription = Geolocator.getPositionStream(
      locationSettings: _settings(background: background),
    ).listen(_onPosition, onError: _onError);
    _keepAlive?.cancel();
    _keepAlive = Timer.periodic(_keepAliveCheck, (_) => _resendIfQuiet());
  }

  LocationSettings _settings({required bool background}) {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        intervalDuration: _interval,
        foregroundNotificationConfig: background
            ? const ForegroundNotificationConfig(
                notificationTitle: 'Ride - Tracking activo',
                notificationText: 'Compartiendo tu ubicación en tiempo real.',
                enableWakeLock: true,
              )
            : null,
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS && background) {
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

    final sent = _lastSent;
    if (sent != null && _meters(sent, position) < 1) return;
    final sentAt = _lastSentAt;
    if (sentAt != null &&
        DateTime.now().difference(sentAt) < _minBetweenSends) {
      return;
    }
    unawaited(_send(position));
  }

  /// Un error del stream es definitivo: se limpia todo para que la próxima
  /// llamada a [start] pueda volver a intentarlo. Si no, el reenvío seguiría
  /// mostrando "vivo" a un conductor congelado en un punto.
  void _onError(Object error, StackTrace stackTrace) {
    ErrorReporter.report(
      error,
      stackTrace,
      reason: 'DriverTrackingService: GPS',
    );
    unawaited(stop());
  }

  Future<void> _resendIfQuiet() async {
    final sentAt = _lastSentAt;
    final position = _lastSent ?? _last;
    if (!isTracking || sentAt == null || position == null) return;
    if (DateTime.now().difference(sentAt) < _keepAliveAfter) return;
    await _send(position);
  }

  /// Un solo punto, sin esperar al próximo movimiento.
  Future<void> sendCurrent() async {
    final position = await _device.readPosition();
    if (position == null) return;
    _last = position;
    MockLocationDetector.instance.check(position, origin: 'lectura puntual');
    await _send(position);
  }

  /// Un envío que falla no corta los siguientes.
  Future<void> _send(Position position) async {
    try {
      await sendPosition(Coordinates(position.latitude, position.longitude));
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'DriverTrackingService: enviar');
    }
    _lastSent = position;
    _lastSentAt = DateTime.now();
  }

  Future<void> sendPosition(Coordinates position) =>
      _trips.updateDriverPosition(tripId, position);

  Future<void> stop() async {
    _keepAlive?.cancel();
    _keepAlive = null;
    final subscription = _subscription;
    _subscription = null;
    _lastSent = null;
    _lastSentAt = null;
    await subscription?.cancel();
  }
}
