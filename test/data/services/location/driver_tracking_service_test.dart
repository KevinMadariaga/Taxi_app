import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/data/services/location/driver_tracking_service.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

class _Trips extends Fake implements TripFirestoreService {
  final sent = <double>[];
  bool offline = false;
  bool live = true;

  @override
  bool hasLivePosition(String tripId) => live;

  @override
  Future<void> updateDriverPosition(String tripId, Coordinates position) {
    sent.add(position.latitude);
    // Sin red, una escritura de Firestore no termina.
    return offline ? Completer<void>().future : Future.value();
  }
}

class _Device extends Fake implements DeviceLocationService {
  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<Position?> readPosition() async => _at(1, DateTime(2026));
}

class _Gps extends GeolocatorPlatform {
  final points = StreamController<Position>.broadcast();

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) =>
      points.stream;
}

Position _at(double lat, DateTime time) => Position(
  latitude: lat,
  longitude: -73,
  timestamp: time,
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  late _Trips trips;
  late _Gps gps;
  final begin = DateTime(2026);

  setUp(() {
    trips = _Trips();
    GeolocatorPlatform.instance = gps = _Gps();
  });

  /// Conduce [minutes] con un punto cada 10 s. Devuelve los que vio su mapa.
  int drive(FakeAsync async, {bool onBoard = false, required int minutes}) {
    DateTime now() => begin.add(async.elapsed);
    final service = DriverTrackingService(
      tripId: 'v1',
      trips: trips,
      device: _Device(),
      now: now,
    );
    var seen = 0;
    service.positions.listen((_) => seen++);
    unawaited(service.start(onBoard: onBoard));
    async.elapse(const Duration(seconds: 30));
    for (var i = 1; i <= minutes * 6; i++) {
      gps.points.add(_at(1 + i * 0.0005, now()));
      async.elapse(const Duration(seconds: 10));
    }
    unawaited(service.stop());
    async.elapse(const Duration(minutes: 10));
    return seen;
  }

  test('hacia la recogida: un envío al empezar y uno cada 30 s', () {
    fakeAsync((async) {
      final seen = drive(async, minutes: 7);
      expect(trips.sent.length, inInclusiveRange(14, 16));
      expect(seen, greaterThan(40), reason: 'su mapa recibe todos');
    });
  });

  test('en ruta: uno cada 60 s, también en segundo plano', () {
    fakeAsync((async) {
      final seen = drive(async, onBoard: true, minutes: 7);
      expect(trips.sent.length, inInclusiveRange(7, 9));
      expect(seen, greaterThan(40));
    });
  });

  for (final onBoard in [true, false]) {
    test('cliente de versión vieja: el ritmo de siempre ($onBoard)', () {
      trips.live = false;
      fakeAsync((async) {
        drive(async, onBoard: onBoard, minutes: 7);
        expect(trips.sent.length, greaterThan(40));
      });
    });
  }

  test('al subir el cliente cambia el ritmo sin reiniciar el GPS', () {
    fakeAsync((async) {
      final service = DriverTrackingService(
        tripId: 'v1',
        trips: trips,
        device: _Device(),
        now: () => begin.add(async.elapsed),
      );
      unawaited(service.start());
      async.flushMicrotasks();
      unawaited(service.start(onBoard: true));
      async.elapse(const Duration(seconds: 40));
      gps.points.add(_at(1.001, begin.add(async.elapsed)));
      async.elapse(const Duration(seconds: 10));
      expect(trips.sent, hasLength(1));
      async.elapse(const Duration(seconds: 20));
      expect(trips.sent, hasLength(2));
      unawaited(service.stop());
      async.flushMicrotasks();
    });
  });

  test('sin red el GPS arranca igual y no se encolan envíos de más', () {
    trips.offline = true;
    fakeAsync((async) {
      final seen = drive(async, minutes: 7);
      expect(trips.sent.length, inInclusiveRange(14, 16));
      expect(seen, greaterThan(30));
    });
  });

  test('detenido no vuelve a enviar lo mismo', () {
    fakeAsync((async) {
      final service = DriverTrackingService(
        tripId: 'v1',
        trips: trips,
        device: _Device(),
        now: () => begin.add(async.elapsed),
      );
      unawaited(service.start());
      async.elapse(const Duration(minutes: 20));
      expect(trips.sent, hasLength(1));
      unawaited(service.stop());
      async.flushMicrotasks();
    });
  });
}
