import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/driver_presence/connected_drivers_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

void main() {
  group('parsePosition: todos los formatos que ha escrito el conductor', () {
    Coordinates? parse(Map<String, dynamic> d) =>
        ConnectedDriversFirestoreService.parsePosition(d);

    test('ubicacion como GeoPoint', () {
      expect(
        parse({'ubicacion': const GeoPoint(1, 2)}),
        const Coordinates(1, 2),
      );
    });

    test('ubicacion como mapa lat/lng y latitude/longitud', () {
      expect(
        parse({
          'ubicacion': {'lat': 1, 'lng': 2.5},
        }),
        const Coordinates(1, 2.5),
      );
      expect(
        parse({
          'ubicacion': {'latitude': 1, 'longitud': 2},
        }),
        const Coordinates(1, 2),
      );
    });

    test('lat/lng en la raíz, también si ubicacion viene incompleta', () {
      expect(parse({'lat': 3, 'lng': 4}), const Coordinates(3, 4));
      expect(
        parse({
          'ubicacion': {'lat': 9},
          'latitude': 3,
          'longitude': 4,
        }),
        const Coordinates(3, 4),
      );
    });

    test('sin posición: null', () {
      expect(parse({'tipoVehiculo': 'carro'}), isNull);
    });
  });

  test('watchAvailable emite solo conductores con posición', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('conductores_conectados').doc('c1').set({
      'ubicacion': {'lat': 1, 'lng': 2},
    });
    await db.collection('conductores_conectados').doc('c2').set({
      'tipoVehiculo': 'moto',
    });

    final drivers = await ConnectedDriversFirestoreService(
      firestore: db,
    ).watchAvailable().first;

    expect(drivers.map((d) => d.id), ['c1']);
    expect(drivers.single.position, const Coordinates(1, 2));
  });
}
