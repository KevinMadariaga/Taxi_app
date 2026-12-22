import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeFirebaseFirestore db;
  late TripRequestRepositoryFirebase repo;

  setUp(() async {
    db = FakeFirebaseFirestore();
    repo = TripRequestRepositoryFirebase(
      service: TripRequestFirestoreService(firestore: db),
    );
    await db.collection('solicitudes').doc('s1').set({
      'estado': SolicitudEstado.buscando,
    });
  });

  test('una regla de negocio llega como error con su mensaje', () async {
    await db.collection('solicitudes').doc('s1').update({
      'estado': SolicitudEstado.asignado,
    });
    final result = await repo.changeFare('s1', 12000);
    expect(result, isA<Error<void>>());
    final error = (result as Error<void>).error;
    expect(error, isA<AppException>());
    expect('$error', contains('ya no está disponible'));
  });

  test('inactividad: Ok(null) si canceló', () async {
    final result = await repo.cancelForInactivity('s1');
    expect(result, isA<Ok<String?>>());
    expect((result as Ok<String?>).value, isNull);
  });
}
