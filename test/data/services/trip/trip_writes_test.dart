import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

// Los campos los leen versiones viejas de la app y las Cloud Functions.
void main() {
  late FakeFirebaseFirestore db;
  late TripFirestoreService service;

  setUp(() async {
    db = FakeFirebaseFirestore();
    service = TripFirestoreService(firestore: db);
    await db.doc('solicitudes/v1').set({
      'estado': 'en espera',
      'conductor': {'id': 'c1', 'nombre': 'Ana'},
    });
  });

  Future<Map<String, dynamic>> read() async =>
      (await db.doc('solicitudes/v1').get()).data()!;

  test('la posición va por duplicado y no toca el resto', () async {
    await service.updateDriverPosition('v1', const Coordinates(8.2, -73.3));
    final driver = (await read())['conductor'] as Map;
    expect(driver['nombre'], 'Ana');
    for (final place in [driver, driver['ubicacion'] as Map]) {
      expect(place['lat'], 8.2);
      expect(place['lng'], -73.3);
      expect(place['lastUpdated'], isNotNull);
    }
  });

  test('cada estado guarda sus fechas', () async {
    await service.setStatus('v1', 'en espera');
    expect((await read())['esperaIniciadaEn'], isNotNull);
    await service.setStatus('v1', 'completado');
    final data = await read();
    expect(data['estado'], 'completado');
    expect(data['completedAt'], isNotNull);
    expect(data['fecha de terminacion'], isNotNull);
  });

  test('sin respuesta solo si todavía está en espera', () async {
    await service.setStatus('v1', 'en camino');
    await service.markNoResponse('v1');
    expect((await read())['estado'], 'en camino');
    await service.setStatus('v1', 'en espera');
    // Alguien dio más tiempo y este teléfono no se había enterado.
    await service.markNoResponse('v1', waitingSince: DateTime(2020));
    expect((await read())['estado'], 'en espera');
    await service.markNoResponse('v1');
    expect((await read())['estado'], 'sin respuesta');
  });

  test('cancelar con y sin aviso de penalización', () async {
    await service.cancel('v1', by: 'cliente', reason: 'Demora');
    var data = await read();
    expect(data['estado'], 'cancelado');
    expect(data['cancelledBy'], 'cliente');
    expect(data['cancelReason'], 'Demora');
    expect(data['cancelledAt'], isNotNull);
    expect(data.containsKey('avisoPenalizacion'), isFalse);
    await service.cancel('v1', by: 'cliente', penaltyNotified: true);
    data = await read();
    expect(data['avisoPenalizacion'], isTrue);
  });
}
