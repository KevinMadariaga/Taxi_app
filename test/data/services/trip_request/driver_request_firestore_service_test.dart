import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository_firebase.dart';
import 'package:taxi_app/data/services/trip_request/driver_request_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';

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
  const driver = DriverProfile(
    id: 'c1',
    name: 'Nombre viejo',
    plate: 'OLD111',
    rating: 4.5,
    ratingCount: 8,
  );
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
  Future<void> seedDriver([Map<String, dynamic> extra = const {}]) =>
      db.collection('usuarios').doc('c1').set({
        'membresia': 'activa',
        'disponible': true,
        'nombre': 'Juan Carlos',
        'apellido': 'Rodríguez',
        ...extra,
      });
  Future<Map<String, dynamic>> request() async =>
      (await db.collection('solicitudes').doc('s1').get()).data()!;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = DriverRequestFirestoreService(firestore: db);
  });

  group('accept', () {
    test('asigna con el nombre fresco y lo saca de los disponibles', () async {
      await seedRequest();
      await seedDriver();
      await db.collection('conductores_conectados').doc('c1').set({
        'ubicacion': {'lat': 1, 'lng': 1},
      });

      await service.accept('s1', driver: driver, position: position);

      final data = await request();
      expect(data['estado'], 'asignado');
      expect(data['estadoContraoferta'], 'sin_contraoferta');
      expect(data['fecha de aceptacion conductor'], isNotNull);
      final payload = data['conductor'] as Map;
      expect(payload['id'], 'c1');
      expect(payload['nombre'], 'Juan Carlos Rodríguez');
      expect(payload['placa'], 'OLD111');
      expect(payload['lat'], 10);
      expect(payload['lng'], 11);
      expect(payload['calificacionPromedio'], 4.5);
      expect(payload['totalCalificaciones'], 8);
      final presence = await db
          .collection('conductores_conectados')
          .doc('c1')
          .get();
      expect(presence.exists, isFalse);
      // Su botón "Conectado" no se apaga al tomar un viaje.
      final user = await db.collection('usuarios').doc('c1').get();
      expect(user.data()!['disponible'], isTrue);
    });

    test('copia los datos de cobro para que el cliente los vea', () async {
      await seedRequest();
      await seedDriver({
        'pagos': {'nequi': '3001234567', 'banco': '', 'cuenta': ''},
      });
      await service.accept('s1', driver: driver);
      expect((await request())['conductor']['pagos'], {
        'nequi': '3001234567',
        'banco': '',
        'cuenta': '',
      });
    });

    test('sin datos de cobro no escribe pagos', () async {
      await seedRequest();
      await seedDriver();
      await service.accept('s1', driver: driver);
      expect((await request())['conductor'], isNot(contains('pagos')));
    });

    test('sin membresía, o vencida, no toma el viaje', () async {
      await seedRequest();
      await seedDriver({'membresia': ''});
      await expectLater(
        service.accept('s1', driver: driver),
        throwsA(isA<MembershipInactiveException>()),
      );
      await seedDriver({
        'membresiaVence': Timestamp.fromDate(
          DateTime.now().subtract(const Duration(days: 1)),
        ),
      });
      await expectLater(
        service.accept('s1', driver: driver),
        throwsA(isA<MembershipInactiveException>()),
      );
      expect((await request())['estado'], 'buscando');
    });

    test('ya tomada o inexistente', () async {
      await seedDriver();
      await expectLater(
        service.accept('s1', driver: driver),
        throwsA(isA<RequestUnavailableException>()),
      );
      await seedRequest({'estado': 'asignado'});
      await expectLater(
        service.accept('s1', driver: driver),
        throwsA(isA<RequestUnavailableException>()),
      );
    });
  });

  test(
    'dos conductores: gana el primero y al segundo le deja de salir',
    () async {
      await seedDriver();
      await seedRequest({});
      expect(await service.watchOpen('c2').first, hasLength(1));
      await service.accept('s1', driver: driver);

      const second = DriverProfile(id: 'c2', name: 'Otro');
      await db.collection('usuarios').doc('c2').set({'membresia': 'activa'});
      await expectLater(
        service.accept('s1', driver: second),
        throwsA(isA<RequestUnavailableException>()),
      );
      await expectLater(
        service.sendCounteroffer('s1', fare: 9000, driver: second),
        throwsA(isA<RequestUnavailableException>()),
      );
      expect(((await request())['conductor'] as Map)['id'], 'c1');
      expect(await service.watchOpen('c2').first, isEmpty);
      expect(
        await service.watchAvailability('s1', 'c2').first,
        RequestAvailability.unavailable,
      );
      expect(await service.watchAssigned('c2').first, isNull);
    },
  );

  group('sendCounteroffer', () {
    test('escribe la oferta propia y la legacy, sin dejar de buscar', () async {
      await seedRequest();
      await seedDriver();
      await service.sendCounteroffer('s1', fare: 15000, driver: driver);

      final data = await request();
      expect(data['estado'], 'buscando');
      expect(data['estadoContraoferta'], 'pendiente_cliente');
      expect(data['contraoferta']['valor'], 15000);
      expect(data['contraofertas']['c1']['valor'], 15000);
      expect(
        data['contraofertas']['c1']['conductor']['nombre'],
        'Juan Carlos Rodríguez',
      );
    });

    test('un viaje ya asignado no vuelve a la búsqueda', () async {
      await seedRequest({'estado': 'asignado'});
      await expectLater(
        service.sendCounteroffer('s1', fare: 15000, driver: driver),
        throwsA(isA<RequestUnavailableException>()),
      );
    });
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
