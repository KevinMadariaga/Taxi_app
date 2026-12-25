import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository_firebase.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

/// Anota el orden de las escrituras y puede fallar al guardar el código.
class _SpyService extends TripFirestoreService {
  _SpyService(FirebaseFirestore db) : super(firestore: db);

  final writes = <String>[];
  bool failCode = false;

  @override
  Future<void> savePickupCode(String tripId, String code) {
    if (failCode) throw StateError('sin red');
    writes.add('codigo');
    return super.savePickupCode(tripId, code);
  }

  @override
  Future<void> setStatus(
    String tripId,
    String status, {
    Map<String, dynamic> extra = const {},
  }) {
    writes.add(status);
    return super.setStatus(tripId, status, extra: extra);
  }
}

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeFirebaseFirestore db;
  late _SpyService service;
  late TripRepositoryFirebase repo;

  Future<void> seed(String status) =>
      db.collection('solicitudes').doc('v1').set({'estado': status});

  Future<Map<String, dynamic>> saved() async =>
      (await db.collection('solicitudes').doc('v1').get()).data()!;

  Future<PickupCodeResult> validate(String code) async =>
      (await repo.startRide('v1', code) as Ok<PickupCodeResult>).value;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = _SpyService(db);
    repo = TripRepositoryFirebase(service: service);
  });

  group('reportArrival', () {
    test('guarda el código ANTES de mover el estado', () async {
      await seed(SolicitudEstado.asignado);
      expect(await repo.reportArrival('v1'), isA<Ok<void>>());

      expect(service.writes, ['codigo', SolicitudEstado.enEspera]);
      final data = await saved();
      expect(data['estado'], SolicitudEstado.enEspera);
      expect(data['verificacion']['codigo'], matches(r'^\d{4}$'));
      expect(data['verificacion']['validadoEn'], isNull);
      expect(data['verificacion']['intentosFallidos'], 0);
      expect(data['esperaIniciadaEn'], isA<Timestamp>());
    });

    test('si no se guarda el código, el viaje no queda en espera', () async {
      await seed(SolicitudEstado.asignado);
      service.failCode = true;
      expect(await repo.reportArrival('v1'), isA<Error<void>>());
      expect((await saved())['estado'], SolicitudEstado.asignado);

      service.failCode = false;
      expect(await repo.reportArrival('v1'), isA<Ok<void>>());
      expect((await saved())['estado'], SolicitudEstado.enEspera);
    });

    test('repetirla no cambia el código que el cliente ya ve', () async {
      await seed(SolicitudEstado.asignado);
      await repo.reportArrival('v1');
      final first = (await saved())['verificacion']['codigo'];
      await repo.reportArrival('v1');
      expect((await saved())['verificacion']['codigo'], first);
    });
  });

  group('startRide', () {
    test('sin código todavía', () async {
      await seed(SolicitudEstado.enEspera);
      expect(await validate('1234'), PickupCodeResult.notGenerated);
    });

    test('los errores se cuentan pero no bloquean', () async {
      await seed(SolicitudEstado.enCamino);
      await service.savePickupCode('v1', '4827');

      for (var i = 0; i < 5; i++) {
        expect(await validate('1111'), PickupCodeResult.incorrect);
      }
      var data = await saved();
      expect(data['verificacion']['intentosFallidos'], 5);
      expect(data['estado'], SolicitudEstado.enCamino);

      expect(await validate(' 4827 '), PickupCodeResult.correct);
      data = await saved();
      expect(data['estado'], SolicitudEstado.enRuta);
      expect(data['verificacion']['validadoEn'], isA<Timestamp>());
      expect(data['verificacion']['codigo'], '4827');
    });

    test('el cliente ve el código hasta que se valida', () async {
      await seed(SolicitudEstado.enCamino);
      await service.savePickupCode('v1', '4827');
      expect((await repo.watchPickupCode('v1').first)?.validated, isFalse);
      await repo.startRide('v1', '4827');
      expect((await repo.watchPickupCode('v1').first)?.validated, isTrue);
    });
  });

  test('quién cancela y por qué, con las claves que lee el servidor', () async {
    await seed(SolicitudEstado.asignado);
    await repo.cancelAsDriver('v1', reason: 'El cliente no aparece');
    var data = await saved();
    expect(data['estado'], SolicitudEstado.cancelado);
    expect(data['cancelledBy'], 'conductor');
    expect(data['cancelReason'], 'El cliente no aparece');

    await seed(SolicitudEstado.asignado);
    await repo.cancelAsClient('v1');
    data = await saved();
    expect(data['cancelledBy'], 'cliente');
    expect(data.containsKey('cancelReason'), isFalse);

    await seed(SolicitudEstado.enRuta);
    await repo.cancelAsClient('v1', reason: 'Cambié de planes');
    data = await saved();
    expect(data['estado'], SolicitudEstado.cancelado);
    expect(data['cancelledBy'], 'cliente');
    expect(data['cancelReason'], 'Cambié de planes');
    expect(data.containsKey('avisoPenalizacion'), isFalse);

    await seed(SolicitudEstado.enRuta);
    await repo.cancelAsDriver(
      'v1',
      reason: 'Otro motivo',
      penaltyNotified: true,
    );
    expect((await saved())['avisoPenalizacion'], isTrue);
  });

  test('sin respuesta no pisa al cliente que alcanzó a confirmar', () async {
    await seed(SolicitudEstado.enEspera);
    await repo.confirmOnMyWay('v1');
    await repo.markNoResponse('v1');
    expect((await saved())['estado'], SolicitudEstado.enCamino);
  });

  group('más tiempo', () {
    final old = Timestamp.fromDate(DateTime(2020));
    Future<void> waiting() async {
      await seed(SolicitudEstado.enEspera);
      await db.collection('solicitudes').doc('v1').update({
        'esperaIniciadaEn': old,
      });
    }

    test('la espera vuelve a empezar; el cliente, una sola vez', () async {
      await waiting();
      await repo.extendWait('v1', asClient: true);
      var data = await saved();
      expect(data['esperaIniciadaEn'], isNot(old));
      expect((await repo.watch('v1').first).clientExtendedWait, isTrue);

      await waiting();
      await db.collection('solicitudes').doc('v1').update({
        'esperaAmpliadaPorCliente': true,
      });
      await repo.extendWait('v1', asClient: true);
      data = await saved();
      expect(data['esperaIniciadaEn'], old);

      await repo.extendWait('v1', asClient: false);
      expect((await saved())['esperaIniciadaEn'], isNot(old));
    });

    test('no toca un viaje que ya no está en espera', () async {
      await waiting();
      await repo.confirmOnMyWay('v1');
      await repo.extendWait('v1', asClient: false);
      expect((await saved())['esperaIniciadaEn'], old);
    });

    test('si el tiempo se amplió, la espera vieja ya no cancela', () async {
      await waiting();
      await repo.extendWait('v1', asClient: true);
      await repo.markNoResponse('v1', waitingSince: old.toDate());
      expect((await saved())['estado'], SolicitudEstado.enEspera);

      final since = (await repo.watch('v1').first).waitingSince;
      await repo.markNoResponse('v1', waitingSince: since);
      expect((await saved())['estado'], SolicitudEstado.sinRespuesta);
    });
  });

  test('el método de pago se guarda con las dos claves', () async {
    await seed(SolicitudEstado.enRuta);
    await repo.setPaymentMethod('v1', 'Nequi');
    final data = await saved();
    expect(data['paymentMethod'], 'Nequi');
    expect(data['metodoPago'], 'Nequi');
    expect(data['estado'], SolicitudEstado.enRuta);
  });

  test('terminar deja la fecha con las dos claves', () async {
    await seed(SolicitudEstado.enRuta);
    await repo.finish('v1');
    final data = await saved();
    expect(data['estado'], SolicitudEstado.completado);
    expect(data['completedAt'], isA<Timestamp>());
    expect(data['fecha de terminacion'], isA<Timestamp>());
    expect(data.containsKey('motivoTerminacion'), isFalse);
  });

  test(
    'terminar lejos del destino guarda por qué y a cuántos metros',
    () async {
      await seed(SolicitudEstado.enRuta);
      await repo.finish(
        'v1',
        reason: 'Vía cerrada',
        metersFromDestination: 812.4,
      );
      final data = await saved();
      expect(data['estado'], SolicitudEstado.completado);
      expect(data['motivoTerminacion'], 'Vía cerrada');
      expect(data['distanciaDestinoMetros'], 812);
    },
  );

  test('los datos del conductor no borran los demás', () async {
    await db.collection('solicitudes').doc('v1').set({
      'estado': SolicitudEstado.asignado,
      'conductor': {'id': 'c1', 'nombre': 'Juan', 'placa': 'ABC123'},
    });
    // Una placa que ya no viene no borra la del viaje.
    await repo.updateDriver(
      'v1',
      before: const DriverProfile(id: 'c1', name: 'Juan', plate: 'ABC123'),
      after: const DriverProfile(
        id: 'c1',
        name: 'Juan Pérez',
        vehicleColor: 'Rojo',
      ),
    );
    final trip = await repo.watch('v1').first;
    expect(trip.driver.name, 'Juan Pérez');
    expect(trip.driver.plate, 'ABC123');
    expect(trip.driver.vehicleColor, 'Rojo');
    expect(trip.status, SolicitudEstado.asignado);
  });

  test(
    'la foto y el vehículo no se copian: los del viaje son los aprobados',
    () async {
      await db.collection('solicitudes').doc('v1').set({
        'estado': SolicitudEstado.asignado,
        'conductor': {
          'id': 'c1',
          'nombre': 'Juan',
          'foto': 'aprobada.jpg',
          'placa': 'ABC123',
        },
      });
      await repo.updateDriver(
        'v1',
        before: const DriverProfile(id: 'c1', name: 'Juan', photoUrl: 'a.jpg'),
        after: const DriverProfile(
          id: 'c1',
          name: 'Juan Pérez',
          photoUrl: 'nueva.jpg',
          plate: 'XYZ999',
          vehiclePhotoUrl: 'otro.jpg',
          vehicleModel: 'Logan',
        ),
      );
      final conductor = (await saved())['conductor'] as Map;
      expect(conductor['nombre'], 'Juan Pérez');
      expect(conductor['foto'], 'aprobada.jpg');
      expect(conductor['placa'], 'ABC123');
      expect(conductor.keys, isNot(contains('fotoVehiculo')));
      expect(conductor.keys, isNot(contains('modeloVehiculo')));
    },
  );

  test('un viaje borrado llega sin estado', () async {
    expect((await repo.watch('no-existe').first).status, isEmpty);
  });

  test('si las reglas cortan la lectura, avisa que ya no está', () async {
    final repo = TripRepositoryFirebase(
      service: TripFirestoreService(firestore: _DeniedFirestore()),
    );
    await expectLater(
      repo.watch('v1'),
      emitsError(isA<TripUnavailableException>()),
    );
    // Al reabrir la app: no existe, que no es lo mismo que "sin conexión".
    final found = await repo.find('v1');
    expect(found, isA<Ok<Trip?>>().having((r) => r.value, 'viaje', isNull));
  });
}

// ignore: subtype_of_sealed_class
class _DeniedFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _DeniedCollection();
}

// ignore: subtype_of_sealed_class
class _DeniedCollection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => _DeniedDoc();
}

// ignore: subtype_of_sealed_class
class _DeniedDoc extends Fake
    implements DocumentReference<Map<String, dynamic>> {
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.error(
    FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
  );
}
