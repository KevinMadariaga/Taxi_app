import 'dart:convert';

import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository_local.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/recent_places/recent_places_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  // La clave y el formato son los de la app publicada.
  const key = 'historial_destinos_u1';

  final repo = RecentPlacesRepositoryLocal(
    auth: FirebaseAuthService(
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
    ),
    service: RecentPlacesService(),
  );

  Future<List<RecentPlace>> recent() async =>
      (await repo.getRecent() as Ok<List<RecentPlace>>).value;

  test('lee el historial guardado y descarta lo dañado', () async {
    SharedPreferences.setMockInitialValues({
      key: [
        '{"nombre":"UFPS","direccion":"Vía Acolsure","lat":8.24,"lng":-73.32}',
        '{"nombre":"Sin punto","direccion":"x"}',
        'no es json',
        '{"nombre":"","direccion":"Calle 10","lat":8.25,"lng":-73.35}',
      ],
      'historial_destinos_otro': ['{"nombre":"Ajeno","lat":1.0,"lng":1.0}'],
    });
    final places = await recent();
    expect(places.map((p) => p.name), ['UFPS', 'Calle 10']);
    expect(places.first.position, const Coordinates(8.24, -73.32));
  });

  test('add: primero, sin duplicar y con un máximo de seis', () async {
    SharedPreferences.setMockInitialValues({});
    Future<void> add(String name, double lat) => repo.add(
      RecentPlace(
        name: name,
        address: 'Centro',
        position: Coordinates(lat, -73.35),
      ),
    );
    for (var i = 1; i <= 7; i++) {
      await add('$i', i.toDouble());
    }
    await add('5 otra vez', 5.00005);
    expect((await recent()).map((p) => p.name), [
      '5 otra vez',
      '7',
      '6',
      '4',
      '3',
      '2',
    ]);
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getStringList(key)!.first), {
      'nombre': '5 otra vez',
      'direccion': 'Centro',
      'lat': 5.00005,
      'lng': -73.35,
    });
  });
}
