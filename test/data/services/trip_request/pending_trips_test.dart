import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/utils/app_exception.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TripRequestFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = TripRequestFirestoreService(firestore: db);
  });

  Future<void> seed(
    String id,
    String status, {
    bool notify = false,
    DateTime? at,
  }) => db.collection('solicitudes').doc(id).set({
    'cliente': {'id': 'u1'},
    'estado': status,
    if (notify) 'avisarAlEncontrar': true,
    'destino': {'title': 'Parque'},
    if (at != null) 'programadaPara': Timestamp.fromDate(at),
  });

  test(
    'solo lo que anda sin su pantalla abierta, lo más próximo primero',
    () async {
      await seed('tarde', 'programada', at: DateTime(2026, 1, 3));
      await seed('pronto', 'programada', at: DateTime(2026, 1, 2));
      await seed('busca', 'buscando', notify: true);
      await seed('con-pantalla', 'buscando');
      await seed('asignado-con-pantalla', 'asignado');
      await seed('terminado', 'completado', notify: true);

      final trips = await service.watchPending('u1').first;
      expect(trips.map((t) => t.id), ['busca', 'pronto', 'tarde']);
      expect(trips.first.kind, PendingTripKind.searching);
      expect(trips.last.kind, PendingTripKind.scheduled);
      expect(trips.last.destination, 'Parque');

      final found = TripRequestFirestoreService.parsePending('x', const {
        'estado': 'asignado',
        'avisarAlEncontrar': true,
      });
      expect(found!.kind, PendingTripKind.driverFound);
    },
  );

  test('cancela si sigue programado o buscando', () async {
    for (final status in ['programada', 'buscando']) {
      await seed('s1', status, notify: true);
      await service.cancelPending('s1');
      final data = (await db.doc('solicitudes/s1').get()).data()!;
      expect(data['estado'], 'cancelado');
      expect(data['cancelledBy'], 'cliente');
      expect(data['cancelledAt'], isA<Timestamp>());
    }
  });

  test('no cancela el viaje que un conductor acaba de aceptar', () async {
    await seed('s1', 'asignado', notify: true);
    await expectLater(
      service.cancelPending('s1'),
      throwsA(isA<AppException>()),
    );
    final data = (await db.doc('solicitudes/s1').get()).data()!;
    expect(data['estado'], 'asignado');
  });
}
