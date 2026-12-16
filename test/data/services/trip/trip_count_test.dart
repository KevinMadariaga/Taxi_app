import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';

void main() {
  test(
    'countCompleted cuenta solo los completados, por cliente o conductor',
    () async {
      final db = FakeFirebaseFirestore();
      for (final (client, status) in [
        ('u1', 'completado'),
        ('u1', 'completado'),
        ('u1', 'cancelado'),
        ('u2', 'completado'),
      ]) {
        await db.collection('solicitudes').add({
          'cliente': {'id': client},
          'conductor': {'id': 'c1'},
          'estado': status,
        });
      }
      final service = TripFirestoreService(firestore: db);
      expect(await service.countCompleted('u1', asDriver: false), 2);
      expect(await service.countCompleted('c1', asDriver: true), 3);
    },
  );
}
