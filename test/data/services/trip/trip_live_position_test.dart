import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TripFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = TripFirestoreService(firestore: db);
  });

  Future<List<Trip>> watch({required String status, bool live = true}) async {
    await db.doc('solicitudes/v1').set({
      'estado': status,
      if (live) 'gpsVivo': true,
      'conductor': {
        'id': 'c1',
        'lat': 1.0,
        'lng': 1.0,
        'ubicacion': {'lat': 1.0, 'lng': 1.0},
        'lastUpdated': Timestamp.fromDate(DateTime(2026)),
      },
    });
    final seen = <Trip>[];
    final subscription = service.watch('v1').listen(seen.add);
    addTearDown(subscription.cancel);
    await pumpEventQueue();
    return seen;
  }

  Future<Map<String, dynamic>?> livePosition() async =>
      (await db.doc('solicitudes/v1/vivo/posicion').get()).data();

  for (final status in ['asignado', 'en espera', 'en camino', 'en ruta']) {
    test('$status: escribe y lee vivo/posicion, no la solicitud', () async {
      final seen = await watch(status: status);
      await service.updateDriverPosition('v1', const Coordinates(8.2, -73.3));
      await pumpEventQueue();

      expect((await livePosition())!['lat'], 8.2);
      final trip = (await db.doc('solicitudes/v1').get()).data()!;
      expect((trip['conductor'] as Map)['lat'], 1.0);
      expect(seen.last.driver.position!.latitude, 8.2);
      expect((await service.findLive()).single.position!.latitude, 8.2);
    });
  }

  test('un cliente de versión vieja la recibe en la solicitud', () async {
    final seen = await watch(status: 'asignado', live: false);
    await service.updateDriverPosition('v1', const Coordinates(8.2, -73.3));
    await pumpEventQueue();

    expect(await livePosition(), isNull);
    expect(seen.last.driver.position!.latitude, 8.2);
  });

  test('una vivo/posicion vieja no tapa a la de la solicitud', () async {
    await db.doc('solicitudes/v1/vivo/posicion').set({
      'lat': 9.0,
      'lng': 9.0,
      'updatedAt': Timestamp.fromDate(DateTime(2025)),
    });
    final seen = await watch(status: 'en ruta');
    expect(seen.last.driver.position!.latitude, 1.0);
  });

  test('si las reglas no dejan escribir vivo, va a la solicitud', () async {
    db = FakeFirebaseFirestore(
      securityRules: '''
service cloud.firestore {
  match /databases/{database}/documents {
    match /solicitudes/{id} { allow read, write; }
  }
}''',
    );
    service = TripFirestoreService(firestore: db);
    final seen = await watch(status: 'en ruta');
    await service.updateDriverPosition('v1', const Coordinates(8.2, -73.3));
    await pumpEventQueue();

    expect(seen.last.driver.position!.latitude, 8.2);
  });

  test('al reabrir, el primer viaje ya trae la posición en vivo', () async {
    await db.doc('solicitudes/v1/vivo/posicion').set({
      'lat': 5.0,
      'lng': 5.0,
      'updatedAt': Timestamp.fromDate(DateTime(2027)),
    });
    final seen = await watch(status: 'asignado');
    expect(seen.first.driver.position!.latitude, 5.0);
  });
}
