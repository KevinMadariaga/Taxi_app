import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/estado_contraoferta.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/services/trip_request/trip_request_firestore_service.dart';
import 'package:taxi_app/utils/app_exception.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TripRequestFirestoreService service;

  Map<String, dynamic> offer(
    double fare, {
    String estado = 'pendiente_cliente',
  }) => {
    'estado': estado,
    'valor': fare,
    'conductor': {
      'id': 'c1',
      'nombre': 'Ana',
      'placa': 'ABC123',
      'rating': 4.5,
    },
  };

  Future<void> seed({
    String estado = SolicitudEstado.buscando,
    Map<String, dynamic>? offers,
  }) => db.collection('solicitudes').doc('s1').set({
    'estado': estado,
    'tipoVehiculo': 'moto',
    'tarifa': {'total': 9000},
    'destino': {'lat': 8.26, 'lng': -73.37, 'direccion': 'Parque'},
    'conductoresNotificados': 4,
    'contraofertas': ?offers,
  });

  Future<Map<String, dynamic>> doc() async =>
      (await db.collection('solicitudes').doc('s1').get()).data()!;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = TripRequestFirestoreService(firestore: db);
  });

  test(
    'watch lee tarifa, vehículo, destino y solo ofertas pendientes',
    () async {
      await seed(
        offers: {
          'c1': offer(8000),
          'c2': offer(7000, estado: EstadoContraoferta.rechazadaCliente),
        },
      );
      final search = (await service.watch('s1').first)!;
      expect(search.status, SolicitudEstado.buscando);
      expect(search.fare, 9000);
      expect(search.vehicle, VehicleType.moto);
      expect(search.destination?.latitude, 8.26);
      expect(search.notifiedDrivers, 4);
      expect(search.offers.single.driverName, 'Ana');
      expect(search.offers.single.rating, 4.5);
    },
  );

  test('watch da null si el documento no existe', () async {
    expect(await service.watch('nada').first, isNull);
  });

  group('aceptar una contraoferta con la función del servidor', () {
    late List<(String, Map<String, Object?>)> calls;
    FirebaseFunctionsException? failure;

    setUp(() {
      calls = [];
      failure = null;
      service = TripRequestFirestoreService(
        firestore: db,
        call: (name, data) async {
          calls.add((name, data));
          if (failure case final e?) throw e;
          return {'ok': true};
        },
      );
    });

    test('manda la solicitud y el conductor', () async {
      await service.acceptOffer('s1', 'c1');
      expect(calls.single.$1, 'aceptarContraoferta');
      expect(calls.single.$2, {'solicitudId': 's1', 'conductorId': 'c1'});
    });

    test('ese conductor ya no puede: lo dice claro', () async {
      failure = FirebaseFunctionsException(
        code: 'failed-precondition',
        message: 'La solicitud ya no está disponible.',
        details: {'motivo': 'no_disponible'},
      );
      await expectLater(
        service.acceptOffer('s1', 'c1'),
        throwsA(
          isA<AppException>().having(
            (e) => e.message,
            'message',
            'Esa oferta ya no está disponible. Elige otra o espera más '
                'ofertas.',
          ),
        ),
      );
    });
  });

  test('cambiar el valor ya asignada no reabre el viaje', () async {
    await seed(estado: SolicitudEstado.asignado);
    await expectLater(
      service.changeFare('s1', 12000),
      throwsA(isA<AppException>()),
    );
    expect((await doc())['estado'], SolicitudEstado.asignado);
  });

  test('cambiar el valor descarta las contraofertas', () async {
    await seed(offers: {'c1': offer(8000)});
    await service.changeFare('s1', 12000);
    final d = await doc();
    expect(d['tarifa']['total'], 12000);
    expect(d['valorServicioPropuesto'], 12000);
    expect(d.containsKey('contraofertas'), isFalse);
  });

  test('rechazar borra solo esa oferta', () async {
    await seed(offers: {'c1': offer(8000), 'c2': offer(8500)});
    await service.rejectOffer('s1', 'c1');
    expect((await doc())['contraofertas'].keys, ['c2']);
  });

  test('inactividad cancela si sigue buscando', () async {
    await seed();
    expect(await service.cancelForInactivity('s1'), isNull);
    final d = await doc();
    expect(d['estado'], SolicitudEstado.cancelado);
    expect(d['cancelReason'], 'inactividad');
  });

  test('inactividad no cancela un viaje ya asignado', () async {
    await seed(estado: SolicitudEstado.asignado);
    expect(await service.cancelForInactivity('s1'), SolicitudEstado.asignado);
    expect((await doc())['estado'], SolicitudEstado.asignado);
  });

  test('cancelar y avisar escriben sus campos', () async {
    await seed();
    await service.enableNotify('s1');
    expect((await doc())['avisarAlEncontrar'], isTrue);
    await service.cancel('s1');
    final d = await doc();
    expect(d['estado'], SolicitudEstado.cancelado);
    // Desde la comisión, las reglas solo dejan cancelar un viaje ya
    // asignado si dice quién lo cancela.
    expect(d['cancelledBy'], 'cliente');
  });
}
