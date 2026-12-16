import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/core/services/tracking_service.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository_legacy.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _Gps extends Fake implements TrackingService {
  final firstPoint = Completer<bool>();
  Map<String, Object?> options = {};

  @override
  bool isTracking = false;

  @override
  Future<bool> iniciarTrackingConEnvio({
    required String userId,
    required String userType,
    String? solicitudId,
    double distanceFilter = 15.0,
    int timeInterval = 10,
    Function(Position)? onLocationUpdate,
    bool skipPermissionRequest = false,
    bool allowBackground = false,
  }) async {
    options = {
      'userId': userId,
      'userType': userType,
      'solicitudId': solicitudId,
      'allowBackground': allowBackground,
    };
    await firstPoint.future;
    return isTracking = true;
  }

  @override
  Future<void> detenerTracking() async => isTracking = false;
}

void main() {
  setUpAll(setupFirebaseForTests);

  late _Gps gps;
  late TripTrackingLegacy tracking;
  setUp(() {
    gps = _Gps();
    tracking = TripTrackingLegacy(driverId: 'c1', tripId: 'v1', tracking: gps);
  });

  test('envía como conductor, al viaje y también en segundo plano', () async {
    gps.firstPoint.complete(true);
    expect(await tracking.start(), isA<Ok<void>>());
    expect(tracking.active, isTrue);
    expect(gps.options, {
      'userId': 'c1',
      'userType': 'conductor',
      'solicitudId': 'v1',
      'allowBackground': true,
    });
  });

  test('si se cierra el viaje mientras arranca, no queda encendido', () async {
    final starting = tracking.start();
    final stopping = tracking.stop();
    gps.firstPoint.complete(true);
    await starting;
    await stopping;
    expect(tracking.active, isFalse);
  });

  test('pasar a solo primer plano mientras arranca', () async {
    final starting = tracking.start();
    final stopping = tracking.stop();
    final restarting = tracking.start(background: false);
    gps.firstPoint.complete(true);
    await Future.wait([starting, stopping, restarting]);
    expect(tracking.active, isTrue);
    expect(gps.options['allowBackground'], isFalse);
  });

  test('salto del GPS: cuenta el tiempo, no solo la distancia', () {
    Position at(double lat, int second) => Position(
      latitude: lat,
      longitude: -74,
      timestamp: DateTime(2026, 1, 1, 12, 0, second),
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
    // Unos 333 m: imposible en 2 s, normal tras 20 s sin señal.
    final from = at(8, 0);
    expect(TrackingService.esSaltoGps(from, at(8.003, 2)), isTrue);
    expect(TrackingService.esSaltoGps(from, at(8.003, 20)), isFalse);
    expect(TrackingService.esSaltoGps(from, at(8.001, 1)), isFalse);
  });

  test('si el GPS falla devuelve un mensaje para mostrar', () async {
    final starting = tracking.start();
    await pumpEventQueue();
    gps.firstPoint.completeError(Exception('permiso denegado'));
    final result = await starting;
    expect('${(result as Error).error}', contains('permisos de ubicación'));
  });
}
