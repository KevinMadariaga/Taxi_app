import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _CutOffService extends DriverRequestFirestoreService {
  _CutOffService() : super(firestore: FakeFirebaseFirestore());

  final events = StreamController<RequestAvailability>();

  @override
  Stream<RequestAvailability> watchAvailability(String id, String driverId) =>
      events.stream;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupFirebaseForTests);

  late FakeFirebaseFirestore db;
  late DriverRequestFirestoreService service;
  const position = Coordinates(10, 11);

  Future<void> seedRequest([Map<String, dynamic> extra = const {}]) =>
      db.collection('solicitudes').doc('s1').set({
        'estado': SolicitudEstado.buscando,
        'cliente': {
          'id': 'cli',
          'nombre': 'Kevin',
          'ubicacion': {'lat': 8.2, 'lng': -73.3},
        },
        ...extra,
      });
  Future<Map<String, dynamic>> request() async =>
      (await db.collection('solicitudes').doc('s1').get()).data()!;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = DriverRequestFirestoreService(firestore: db);
  });

  group('aceptar y contraofertar con las funciones del servidor', () {
    late List<(String, Map<String, Object?>)> calls;
    Object? response;
    FirebaseFunctionsException? failure;

    setUp(() {
      calls = [];
      response = {'primera': false};
      failure = null;
      service = DriverRequestFirestoreService(
        firestore: db,
        call: (name, data) async {
          calls.add((name, data));
          if (failure case final e?) throw e;
          return response;
        },
      );
    });

    FirebaseFunctionsException rejected(
      String motivo, [
      Map<String, Object?> extra = const {},
    ]) => FirebaseFunctionsException(
      code: 'failed-precondition',
      message: 'Mensaje del servidor.',
      details: {'motivo': motivo, ...extra},
    );

    test('aceptar manda la solicitud, la posición y el valor visto', () async {
      await service.accept('s1', seenFare: 9000, position: position);
      expect(calls.single.$1, 'aceptarSolicitud');
      expect(calls.single.$2, {
        'solicitudId': 's1',
        'valorVisto': 9000,
        'posicion': {'lat': 10, 'lng': 11},
      });
    });

    test('contraofertar manda el valor propuesto', () async {
      await service.sendCounteroffer('s1', fare: 15000);
      expect(calls.single.$1, 'enviarContraoferta');
      expect(calls.single.$2, {'solicitudId': 's1', 'valor': 15000});
    });

    test('sin saldo: cuánto necesita (RF-19)', () async {
      failure = rejected('saldo', {'saldoExigido': 2500});
      await expectLater(
        service.accept('s1', seenFare: 25000),
        throwsA(
          isA<InsufficientBalanceException>()
              .having((e) => e.required, 'required', 2500)
              .having(
                (e) => e.message,
                'message',
                'Abona a tus comisiones para aceptar nuevas solicitudes',
              ),
        ),
      );
      await expectLater(
        service.sendCounteroffer('s1', fare: 25000),
        throwsA(isA<InsufficientBalanceException>()),
      );
    });

    test('valor cambiado: el nuevo (RF-55)', () async {
      failure = rejected('valor_cambio', {'valorNuevo': 12000});
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(
          isA<FareChangedException>().having((e) => e.newFare, 'fare', 12000),
        ),
      );
    });

    test('ya tomada, sin habilitar o el rechazo viejo de membresía', () async {
      failure = rejected('no_disponible');
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(isA<RequestUnavailableException>()),
      );
      // Solo antes de la entrada en vigor: el mensaje del servidor, sin
      // llevar a ninguna pantalla de membresía (RF-3).
      failure = rejected('membresia');
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(
          isA<AppException>()
              .having((e) => e.message, 'message', 'Mensaje del servidor.')
              .having(
                (e) => e,
                'tipo',
                isNot(isA<DriverNotAllowedException>()),
              ),
        ),
      );
      for (final motivo in ['no_habilitado', 'carrera_activa']) {
        failure = rejected(motivo);
        await expectLater(
          service.accept('s1', seenFare: 9000),
          throwsA(
            isA<DriverNotAllowedException>().having(
              (e) => e.message,
              'message',
              'Mensaje del servidor.',
            ),
          ),
        );
      }
    });

    test(
      'sin identidad validada: el estado del servidor (002 RF-48)',
      () async {
        const states = {
          'sin_validar': IdentityState.unverified,
          'en_revision': IdentityState.inReview,
          'rechazada': IdentityState.rejected,
          'bloqueada': IdentityState.blocked,
        };
        for (final MapEntry(:key, :value) in states.entries) {
          failure = rejected('identidad', {'identidad': key});
          await expectLater(
            service.accept('s1', seenFare: 9000),
            throwsA(
              isA<IdentityRequiredException>().having(
                (e) => e.state,
                'state',
                value,
              ),
            ),
          );
          await expectLater(
            service.sendCounteroffer('s1', fare: 9000),
            throwsA(
              isA<IdentityRequiredException>().having(
                (e) => e.state,
                'state',
                value,
              ),
            ),
          );
        }
        // Sin el estado: el diálogo genérico.
        failure = rejected('identidad');
        await expectLater(
          service.accept('s1', seenFare: 9000),
          throwsA(
            isA<IdentityRequiredException>().having(
              (e) => e.state,
              'state',
              isNull,
            ),
          ),
        );
      },
    );

    test('sin la tarjeta del vehículo en uso (004 D-21)', () async {
      failure = rejected('tarjeta');
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(
          isA<CardRequiredException>().having(
            (e) => e.message,
            'message',
            'Sube la tarjeta de propiedad de tu vehículo para aceptar '
                'solicitudes',
          ),
        ),
      );
      await expectLater(
        service.sendCounteroffer('s1', fare: 9000),
        throwsA(isA<CardRequiredException>()),
      );
    });

    test('recargas antes de la comisión: el mensaje del servidor', () async {
      failure = rejected('fase_previa');
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(
          isA<AppException>()
              .having((e) => e.message, 'message', 'Mensaje del servidor.')
              .having(
                (e) => e,
                'tipo',
                isNot(
                  anyOf(
                    isA<DriverNotAllowedException>(),
                    isA<IdentityRequiredException>(),
                  ),
                ),
              ),
        ),
      );
    });

    test('sin red o un error interno: mensaje en español', () async {
      failure = FirebaseFunctionsException(code: 'unavailable', message: '');
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(isA<NoConnectionException>()),
      );
      failure = FirebaseFunctionsException(
        code: 'internal',
        message: 'INTERNAL',
      );
      await expectLater(
        service.accept('s1', seenFare: 9000),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            isNot(contains('INTERNAL')),
          ),
        ),
      );
    });
  });

  test('ya asignada a otro: deja de salirle a los demás', () async {
    await seedRequest({
      'estado': 'asignado',
      'conductor': {'id': 'c1'},
    });
    expect(await service.watchOpen('c2').first, isEmpty);
    expect(
      await service.watchAvailability('s1', 'c2').first,
      RequestAvailability.unavailable,
    );
    expect(await service.watchAssigned('c2').first, isNull);
    expect(await service.watchAssigned('c1').first, 's1');
  });

  test('watchOpen descarta las que no traen cliente o recogida', () async {
    await seedRequest({'tipoVehiculo': 'Moto'});
    await db.collection('solicitudes').add({
      'estado': 'buscando',
      'cliente': {
        'ubicacion': {'lat': 1, 'lng': 1},
      },
    });
    await db.collection('solicitudes').add({
      'estado': 'buscando',
      'cliente': {'id': 'x'},
    });
    final open = await service.watchOpen('c1').first;
    expect(open.map((r) => r.id), ['s1']);
    expect(open.single.vehicleType, 'moto');
  });

  test('watchAssigned solo da viajes activos del conductor', () async {
    await seedRequest({
      'estado': 'completado',
      'conductor': {'id': 'c1'},
    });
    expect(await service.watchAssigned('c1').first, isNull);
    await seedRequest({
      'estado': 'asignado',
      'conductor': {'id': 'c1'},
    });
    expect(await service.watchAssigned('c1').first, 's1');
    expect(await service.watchAssigned('c2').first, isNull);
  });

  group('watchAvailability', () {
    Future<RequestAvailability> when(Map<String, dynamic> data) async {
      await seedRequest(data);
      return service.watchAvailability('s1', 'c1').first;
    }

    test('según estado y dueño', () async {
      expect(await when({}), RequestAvailability.open);
      expect(
        await when({'estado': 'cancelado'}),
        RequestAvailability.cancelledByClient,
      );
      expect(
        await when({
          'estado': 'asignado',
          'conductor': {'id': 'c1'},
        }),
        RequestAvailability.assignedToMe,
      );
      // Nunca arrastra al conductor al viaje que ganó otro.
      for (final estado in ['asignado', 'en camino', 'completado']) {
        expect(
          await when({
            'estado': estado,
            'conductor': {'id': 'otro'},
          }),
          RequestAvailability.unavailable,
        );
      }
      expect(
        await when({'estado': 'asignado'}),
        RequestAvailability.unavailable,
      );
    });

    test('si las reglas cortan la lectura, deja de estar disponible', () async {
      final cut = _CutOffService();
      final seen = <RequestAvailability>[];
      final done = TripRequestRepositoryFirebase(
        driverService: cut,
      ).watchAvailability('s1', 'c1').forEach(seen.add);
      cut.events
        ..add(RequestAvailability.open)
        ..addError(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
      await done;
      expect(seen, [RequestAvailability.open, RequestAvailability.unavailable]);
    });
  });

  test('ratingFromTrips promedia solo los completados', () async {
    for (final (estado, score) in [
      ('completado', 5),
      ('completado', 3),
      ('cancelado', 1),
    ]) {
      await db.collection('solicitudes').add({
        'estado': estado,
        'conductor': {'id': 'c1'},
        'calificacion': {'score': score},
      });
    }
    expect(await service.ratingFromTrips('c1'), (average: 4.0, count: 2));
  });

  test('markSeen suma de a uno', () async {
    await seedRequest({'vistasConductores': 2});
    await service.markSeen('s1');
    expect((await request())['vistasConductores'], 3);
  });

  group('parseOpen: contraoferta propia', () {
    final data = {
      'estado': 'buscando',
      'cliente': {
        'id': 'cli',
        'ubicacion': {'lat': 1, 'lng': 1},
      },
      'estadoContraoferta': 'pendiente_cliente',
      'contraoferta': {'estado': 'pendiente_cliente', 'valor': 15000},
      'contraofertas': {
        'A': {'valor': 12000},
        'B': {'valor': 15000},
      },
    };
    double? offerFor(String id) => DriverRequestFirestoreService.parseOpen(
      's1',
      data,
      driverId: id,
    )!.myOffer;

    test('cada conductor ve la suya, y ninguno la de otro', () {
      expect(offerFor('A'), 12000);
      expect(offerFor('B'), 15000);
      expect(offerFor('C'), isNull);
    });
  });
}
