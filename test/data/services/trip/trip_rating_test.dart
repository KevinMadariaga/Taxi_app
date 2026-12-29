import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/trip.dart';

void main() {
  late FakeFirebaseFirestore db;
  late TripFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = TripFirestoreService(firestore: db);
  });

  Future<void> addTrip(
    String id, {
    required int day,
    num? rating,
    String client = 'u1',
    String status = 'completado',
  }) => db.collection('solicitudes').doc(id).set({
    'cliente': {'id': client},
    'estado': status,
    'completedAt': Timestamp.fromDate(DateTime(2026, 1, day)),
    'calificacion': ?rating,
  });

  test(
    'sin calificar: el más reciente, aunque tenga más de 20 viajes',
    () async {
      // Ids en orden: sin ordenar por fecha, el 25 quedaba fuera de los 20.
      for (var day = 1; day <= 25; day++) {
        await addTrip(
          'v${day.toString().padLeft(2, '0')}',
          day: day,
          rating: day == 24 ? null : 5,
        );
      }
      await addTrip('otro', day: 28, client: 'u2');
      await addTrip('cancelado', day: 29, status: 'cancelado');
      expect(await service.findUnrated('u1', asDriver: false), 'v24');
    },
  );

  test('sin el índice publicado elige el más reciente de los leídos', () async {
    await addTrip('a', day: 5);
    await addTrip('b', day: 9);
    await addTrip('c', day: 12, rating: 4);
    final docs = (await db.collection('solicitudes').get()).docs;
    expect(TripFirestoreService.latestUnrated(docs, asDriver: false), 'b');
    expect(
      TripFirestoreService.latestUnrated(const [], asDriver: false),
      isNull,
    );
  });

  test('al conductor solo se le pide el último viaje', () async {
    Future<void> driverTrip(String id, int day, {num? rating}) =>
        db.collection('solicitudes').doc(id).set({
          'conductor': {'id': 'c1'},
          'estado': 'completado',
          'completedAt': Timestamp.fromDate(DateTime(2026, 1, day)),
          'calificacionCliente': ?rating,
        });
    await driverTrip('viejo', 1);
    await driverTrip('ultimo', 2);
    expect(await service.findUnrated('c1', asDriver: true), 'ultimo');
    await driverTrip('ultimo', 2, rating: 5);
    expect(await service.findUnrated('c1', asDriver: true), isNull);
  });

  test('cada quien escribe y lee su calificación', () async {
    await addTrip('v1', day: 1);
    await service.rateDriver('v1', const TripRating(2, ' Llegó tarde '));
    await service.rateClient('v1', const TripRating(5));

    final data = (await db.doc('solicitudes/v1').get()).data()!;
    expect(data['calificacion'], 2);
    expect(data['comentarioCalificacion'], 'Llegó tarde');
    expect(data['fechaCalificacion'], isA<Timestamp>());
    expect(data['calificacionCliente'], 5);
    expect(data['comentarioCalificacionCliente'], '');
    expect(data['fechaCalificacionCliente'], isA<Timestamp>());

    final trip = TripFirestoreService.parse('v1', data);
    expect(trip.ratingByClient!.stars, 2);
    expect(trip.ratingByClient!.comment, 'Llegó tarde');
    expect(trip.ratingByDriver!.stars, 5);
    expect(trip.finishedAt, DateTime(2026, 1, 1));
  });

  test('el valor sale de tarifa.total y, si no está, de valorServicio', () {
    expect(
      TripFirestoreService.parse('v1', const {
        'tarifa': {'total': 18500},
        'valorServicio': 9999,
      }).fare,
      18500,
    );
    expect(
      TripFirestoreService.parse('v1', const {'valorServicio': 24000}).fare,
      24000,
    );
    expect(TripFirestoreService.parse('v1', const {}).ratingByClient, isNull);
  });

  test('viaje sin terminar: ni programado ni con "Avísame"', () async {
    Future<void> add(String id, String status, {bool notify = false}) =>
        db.collection('solicitudes').doc(id).set({
          'cliente': {'id': 'u1'},
          'estado': status,
          'avisarAlEncontrar': notify,
        });
    await add('a', 'completado');
    await add('b', 'programada');
    await add('c', 'buscando', notify: true);
    expect(await service.findActive('u1', asDriver: false), isNull);
    await add('d', 'en ruta');
    expect((await service.findActive('u1', asDriver: false))!.id, 'd');
    expect(await service.findActive('u1', asDriver: true), isNull);
    expect((await service.find('c'))!.notifyWhenFound, isTrue);
    expect(await service.find('nada'), isNull);
  });

  test('viajes completados: del más reciente al más viejo', () async {
    await addTrip('a', day: 5);
    await addTrip('b', day: 9, status: 'finalizado');
    await addTrip('c', day: 12, status: 'cancelado');
    await addTrip('d', day: 13, client: 'u2');
    await db.collection('solicitudes').doc('sin-fecha').set({
      'cliente': {'id': 'u1'},
      'status': 'completado',
    });
    final history = await service.watchHistory('u1', asDriver: false).first;
    expect([for (final t in history.trips) t.id], ['b', 'a', 'sin-fecha']);
  });

  test('el historial trae los cancelados en ruta, con su fecha', () async {
    await addTrip('a', day: 5);
    await addTrip('c', day: 12, status: 'cancelado');
    await db.collection('solicitudes').doc('r').set({
      'cliente': {'id': 'u1'},
      'estado': 'cancelado',
      'canceladaEnRuta': true,
      'cancelledAt': Timestamp.fromDate(DateTime(2026, 1, 8)),
    });
    final history = await service.watchHistory('u1', asDriver: false).first;
    expect([for (final t in history.trips) t.id], ['r', 'a']);
    expect(history.trips.first.cancelledOnRoute, isTrue);
  });

  test('historial acotado por fecha', () async {
    await addTrip('a', day: 5);
    await addTrip('b', day: 9, status: 'finalizado');
    await addTrip('c', day: 12);
    await addTrip('ajeno', day: 13, client: 'u2');
    for (final (id, day) in [('r3', 3), ('r10', 10)]) {
      await db.collection('solicitudes').doc(id).set({
        'cliente': {'id': 'u1'},
        'estado': 'cancelado',
        'canceladaEnRuta': true,
        'cancelledAt': Timestamp.fromDate(DateTime(2026, 1, day)),
      });
    }
    final history = await service
        .watchHistory('u1', asDriver: false, since: DateTime(2026, 1, 9))
        .first;
    expect([for (final t in history.trips) t.id], ['c', 'r10', 'b']);
  });

  test('lee la calificación y el destino de los viajes viejos', () {
    final date = DateTime(2025, 3, 4);
    final trip = TripFirestoreService.parse('v', {
      'estado': 'completado',
      'destino': const GeoPoint(4, -74),
      'calificacion_cliente': {
        'puntaje': '4',
        'comentarioCalificacion': 'bien',
        'fecha': Timestamp.fromDate(date),
      },
    });
    expect(trip.ratingByClient!.stars, 4);
    expect(trip.ratingByClient!.comment, 'bien');
    expect(trip.ratingByClient!.date, date);
    expect(trip.destination!.longitude, -74);
    expect(trip.destinationAddress, isEmpty);

    final text = TripFirestoreService.parse('v', {
      'destino': 'Parque',
      'comentarioCalificacion': 'null',
    });
    expect(text.destinationAddress, 'Parque');
    expect(text.ratingByClient, isNull);
  });
}
