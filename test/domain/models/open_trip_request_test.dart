import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';

void main() {
  OpenTripRequest at(String id, double lat, {String? vehicle}) =>
      OpenTripRequest(
        id: id,
        clientId: 'cli-$id',
        pickup: Coordinates(lat, 10),
        vehicleType: vehicle,
      );
  const here = Coordinates(10, 10);
  List<String> ids(List<OpenTripRequest> list) => [for (final r in list) r.id];

  test('el servidor avisa en el mismo radio que muestra la app', () {
    final server = RegExp(
      r'RADIO_REPARTO_METROS = (\d+)',
    ).firstMatch(File('functions/busqueda.js').readAsStringSync())!.group(1)!;
    expect(int.parse(server), nearbyRequestsRadiusKm * 1000);
  });

  test('solo a 4 km, de la más cercana a la más lejana', () {
    final list = nearbyRequests(
      [at('lejana', 10.035), at('fuera', 10.037), at('cercana', 10.005)],
      driver: here,
      vehicleType: null,
    );
    expect(ids(list), ['cercana', 'lejana']);
    expect(list.first.distanceKm, closeTo(0.55, 0.02));
  });

  test('solo las de su vehículo; las que no lo indican, siempre', () {
    final all = [
      at('moto', 10, vehicle: 'moto'),
      at('carro', 10, vehicle: 'carro'),
      at('sin', 10),
    ];
    expect(
      ids(nearbyRequests(all, driver: here, vehicleType: 'carro')).toSet(),
      {'carro', 'sin'},
    );
    expect(nearbyRequests(all, driver: here, vehicleType: null), hasLength(3));
  });

  test('sin GPS todavía las muestra todas, sin distancia', () {
    final list = nearbyRequests(
      [at('a', 10), at('b', 50)],
      driver: null,
      vehicleType: null,
    );
    expect(ids(list), ['a', 'b']);
    expect(list.first.distanceKm, isNull);
  });
}
