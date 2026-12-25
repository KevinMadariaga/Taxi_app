import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_stop.dart';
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

  group('crear la solicitud (004 RF-4, RF-8)', () {
    const client = TripClient(id: 'cli-1', name: 'Kevin', photoUrl: '');
    const stop = TripStop(
      position: Coordinates(8.24, -73.35),
      name: '',
      address: 'Calle 10',
    );
    const draft = TripDraft(
      origin: stop,
      destination: stop,
      vehicle: VehicleType.carro,
      paymentMethod: 'Efectivo',
      comment: '',
      fare: '5000',
    );

    Future<void> requirement(bool on) =>
        db.collection('config').doc('clientes').set({'exigirIdentidad': on});
    Future<void> identity(String state) => db
        .collection('conductores_estado')
        .doc('cli-1')
        .set({'identidad': state});
    Future<int> created() async =>
        (await db
                .collection('solicitudes')
                .where('cliente.id', isEqualTo: 'cli-1')
                .get())
            .size;

    test('sin el documento de la llave, crea como hoy', () async {
      expect(await repo.create(draft, client: client), isA<Ok<String>>());
      expect(await created(), 1);
    });

    test('con la llave apagada, crea sin estar validado', () async {
      await requirement(false);
      await identity('rechazada');
      expect(await repo.create(draft, client: client), isA<Ok<String>>());
      expect(await created(), 1);
    });

    test('con la llave encendida y validado, crea', () async {
      await requirement(true);
      await identity('validada');
      expect(await repo.create(draft, client: client), isA<Ok<String>>());
      expect(await created(), 1);
    });

    for (final (raw, state) in [
      (null, IdentityState.unverified),
      ('en_revision', IdentityState.inReview),
      ('rechazada', IdentityState.rejected),
      ('bloqueada', IdentityState.blocked),
    ]) {
      test('con la llave encendida y $state, no crea nada', () async {
        await requirement(true);
        if (raw != null) await identity(raw);
        final result = await repo.create(draft, client: client);
        final error = (result as Error<String>).error;
        expect((error as IdentityRequiredException).state, state);
        expect(await created(), 0);
      });
    }

    test('sin red falla en el acto y no deja nada en cola', () async {
      final offline = _FailingFirestore('unavailable');
      final result = await TripRequestRepositoryFirebase(
        service: TripRequestFirestoreService(firestore: offline),
      ).create(draft, client: client);
      expect('${(result as Error<String>).error}', contains('conexión'));
      expect(offline.transactions, 1);
      expect((await offline.collection('solicitudes').get()).size, 0);
    });

    TripRequestRepositoryFirebase rejecting(FakeFirebaseFirestore rules) =>
        TripRequestRepositoryFirebase(
          service: TripRequestFirestoreService(firestore: rules),
        );

    test('la regla rechaza y ya no puede pedir: necesita identidad', () async {
      final rules = _FailingFirestore('permission-denied');
      await rules.collection('config').doc('clientes').set({
        'exigirIdentidad': true,
      });
      await rules.collection('conductores_estado').doc('cli-1').set({
        'identidad': 'en_revision',
      });
      final error =
          ((await rejecting(rules).create(draft, client: client))
                  as Error<String>)
              .error;
      expect(
        (error as IdentityRequiredException).state,
        IdentityState.inReview,
      );
    });

    test('la regla rechaza pero sí puede pedir: el error de hoy', () async {
      final rules = _FailingFirestore('permission-denied');
      final error =
          ((await rejecting(rules).create(draft, client: client))
                  as Error<String>)
              .error;
      expect(error, isNot(isA<IdentityRequiredException>()));
      expect('$error', contains('Revisa tu conexión'));
    });
  });

  group('findActive', () {
    Future<void> trip(String estado) =>
        db.collection('solicitudes').doc('t-$estado').set({
          'estado': estado,
          'cliente': {'id': 'cli-1'},
        });

    test('onTripOnly no cuenta una búsqueda ni un programado', () async {
      await trip(SolicitudEstado.buscando);
      await trip(SolicitudEstado.programada);
      final found = await repo.findActive('cli-1', onTripOnly: true);
      expect((found as Ok<String?>).value, isNull);
      expect(
        ((await repo.findActive('cli-1')) as Ok<String?>).value,
        't-${SolicitudEstado.buscando}',
      );
    });

    test('onTripOnly encuentra un viaje en curso', () async {
      await trip(SolicitudEstado.enCamino);
      final found = await repo.findActive('cli-1', onTripOnly: true);
      expect((found as Ok<String?>).value, 't-${SolicitudEstado.enCamino}');
    });
  });
}

/// Firestore cuya transacción falla con [code], como la del teléfono sin red
/// (`unavailable`) o cuando la regla rechaza la escritura (`permission-denied`).
class _FailingFirestore extends FakeFirebaseFirestore {
  _FailingFirestore(this.code);

  final String code;
  int transactions = 0;

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    transactions++;
    throw FirebaseException(plugin: 'cloud_firestore', code: code);
  }
}
