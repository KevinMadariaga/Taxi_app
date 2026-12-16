import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository_firebase.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/favorite_places/favorite_places_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  late FakeFirebaseFirestore db;
  late CollectionReference<Map<String, dynamic>> saved;

  FavoritePlacesRepositoryFirebase repo({bool signedIn = true}) =>
      FavoritePlacesRepositoryFirebase(
        auth: FirebaseAuthService(
          auth: MockFirebaseAuth(
            signedIn: signedIn,
            mockUser: MockUser(uid: 'u1'),
          ),
        ),
        service: FavoritePlacesFirestoreService(firestore: db),
      );

  Future<List<FavoritePlace>> getAll() async =>
      (await repo().getAll() as Ok<List<FavoritePlace>>).value;

  setUp(() {
    db = FakeFirebaseFirestore();
    saved = db.collection('usuarios').doc('u1').collection('favoritos');
  });

  test('add guarda los mismos campos de siempre y devuelve el id', () async {
    final result = await repo().add(
      name: 'Casa',
      address: 'Cra 7',
      position: const Coordinates(8.24, -73.35),
    );
    final doc = await saved.doc((result as Ok<String>).value).get();
    final data = doc.data()!;
    expect(data.remove('createdAt'), isA<Timestamp>());
    expect(data, {
      'userId': 'u1',
      'nombre': 'Casa',
      'direccion': 'Cra 7',
      'ubicacion': const GeoPoint(8.24, -73.35),
      'tipo': 'Favorito',
    });
  });

  test('getAll: recientes primero, con los viejos sin tipo', () async {
    await saved.doc('viejo').set({
      'nombre': 'Viejo',
      'createdAt': Timestamp.fromDate(DateTime(2025)),
    });
    await saved.doc('nuevo').set({
      'nombre': '',
      'direccion': 'Cra 7',
      'tipo': 'Favorito',
      'ubicacion': const GeoPoint(1, 2),
      'createdAt': Timestamp.fromDate(DateTime(2026)),
    });
    await saved.doc('otro').set({'nombre': 'Otro', 'tipo': 'Reciente'});

    final places = await getAll();
    expect(places.map((p) => p.id), ['nuevo', 'viejo']);
    expect(places[0].name, 'Favorito');
    expect(places[0].position, const Coordinates(1, 2));
    expect(places[1].address, 'Viejo');
    expect(places[1].position, isNull);
  });

  test('remove borra solo ese', () async {
    await saved.doc('a').set({'nombre': 'A'});
    await saved.doc('b').set({'nombre': 'B'});
    expect(await repo().remove('a'), isA<Ok<void>>());
    expect((await getAll()).single.id, 'b');
  });

  test('sin sesión: Result.error, nunca lanza', () async {
    expect(await repo(signedIn: false).getAll(), isA<Error<Object>>());
  });
}
