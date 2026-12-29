import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository_device.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/location/driver_tracking_service.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _Gps extends Fake implements DriverTrackingService {
  final firstPoint = Completer<bool>();
  bool? onBoard;

  @override
  bool isTracking = false;

  @override
  Future<void> start({bool onBoard = false}) async {
    this.onBoard = onBoard;
    await firstPoint.future;
    isTracking = true;
  }

  @override
  Future<void> stop() async => isTracking = false;
}

class _OldService extends Fake implements BackgroundTrackingService {
  int stops = 0;

  @override
  Future<void> stop() async => stops++;
}

void main() {
  setUpAll(setupFirebaseForTests);

  late _Gps gps;
  late _OldService oldService;
  late TripTrackingDevice tracking;
  setUp(() {
    gps = _Gps();
    oldService = _OldService();
    tracking = TripTrackingDevice(gps: gps, oldService: oldService);
  });

  test('sin decir otra cosa, va a la recogida', () async {
    gps.firstPoint.complete(true);
    expect(await tracking.start(), isA<Ok<void>>());
    expect(tracking.active, isTrue);
    expect(gps.onBoard, isFalse);
  });

  test('si se cierra el viaje mientras arranca, no queda encendido', () async {
    final starting = tracking.start();
    final stopping = tracking.stop();
    gps.firstPoint.complete(true);
    await starting;
    await stopping;
    expect(tracking.active, isFalse);
    expect(oldService.stops, 1);
  });

  test('cambiar al tramo del destino mientras arranca', () async {
    final starting = tracking.start();
    final stopping = tracking.stop();
    final restarting = tracking.start(onBoard: true);
    gps.firstPoint.complete(true);
    await Future.wait([starting, stopping, restarting]);
    expect(tracking.active, isTrue);
    expect(gps.onBoard, isTrue);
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
    expect(DriverTrackingService.isGpsJump(from, at(8.003, 2)), isTrue);
    expect(DriverTrackingService.isGpsJump(from, at(8.003, 20)), isFalse);
    expect(DriverTrackingService.isGpsJump(from, at(8.001, 1)), isFalse);
  });

  test('si el GPS falla devuelve un mensaje para mostrar', () async {
    final starting = tracking.start();
    await pumpEventQueue();
    gps.firstPoint.completeError(Exception('permiso denegado'));
    final result = await starting;
    expect('${(result as Error).error}', contains('permisos de ubicación'));
  });
}
