import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/report/report_repository_firebase.dart';
import 'package:taxi_app/data/services/report/report_firestore_service.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  test('guarda lo que lee el panel del administrador', () async {
    final db = FakeFirebaseFirestore();
    final repo = ReportRepositoryFirebase(
      service: ReportFirestoreService(firestore: db),
    );
    final result = await repo.reportDriver(
      tripId: 'v1',
      clientId: 'u1',
      driverName: 'Juan',
      reasons: ['Otro'],
      comment: 'Llegó tarde',
    );
    expect(result, isA<Ok<void>>());
    final data = (await db.collection('reportes').get()).docs.single.data();
    expect(data.remove('createdAt'), isA<Timestamp>());
    expect(data, {
      'tipo': 'problema_conductor',
      'solicitudId': 'v1',
      'clienteId': 'u1',
      'conductor': 'Juan',
      'motivos': ['Otro'],
      'comentario': 'Llegó tarde',
      'visto': false,
    });
  });
}
