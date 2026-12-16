import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository_firebase.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/favorite_places/favorite_places_firestore_service.dart';
import 'package:taxi_app/data/services/place_search/place_search_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _Places implements PlaceSearchService {
  bool fail = false;

  @override
  Future<List<PlaceSuggestion>> search(String query) async {
    if (fail) throw Exception('timeout');
    return const [
      PlaceSuggestion(name: 'UFPS', address: 'Vía Acolsure', placeId: 'p1'),
    ];
  }

  @override
  Future<Coordinates?> details(String placeId) async =>
      placeId == 'p1' ? const Coordinates(8.24, -73.32) : null;
}

class _BrokenSaved extends FavoritePlacesFirestoreService {
  _BrokenSaved() : super(firestore: FakeFirebaseFirestore());

  @override
  Future<List<FavoritePlace>> getAll(
    String uid, {
    bool onlyFavorites = false,
  }) async => throw Exception('permission-denied');
}

void main() {
  // `ErrorReporter` necesita Firebase.
  setUpAll(setupFirebaseForTests);

  late FakeFirebaseFirestore db;
  late _Places places;

  PlaceSearchRepositoryFirebase repo({FavoritePlacesFirestoreService? saved}) =>
      PlaceSearchRepositoryFirebase(
        auth: FirebaseAuthService(
          auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
        ),
        saved: saved ?? FavoritePlacesFirestoreService(firestore: db),
        places: places,
      );

  Future<List<String>> search(
    String query, {
    FavoritePlacesFirestoreService? saved,
  }) async {
    final result = await repo(saved: saved).search(query);
    return [
      for (final p in (result as Ok<List<PlaceSuggestion>>).value) p.name,
    ];
  }

  setUp(() async {
    db = FakeFirebaseFirestore();
    places = _Places();
    final saved = db.collection('usuarios').doc('u1').collection('favoritos');
    const center = PlaceSearchRepositoryFirebase.ocanaCenter;
    await saved.add({
      'nombre': 'Casa',
      'direccion': 'Carrera 10',
      'ubicacion': GeoPoint(center.latitude, center.longitude),
    });
    await saved.add({
      'nombre': 'Casa en Bogotá',
      'ubicacion': const GeoPoint(4.7110, -74.0721),
    });
  });

  test('guardados de Ocaña que coinciden y después los de Google', () async {
    expect(await search(' CASA '), ['Casa', 'UFPS']);
    expect(await search('parque'), ['UFPS']);
  });

  test('si falla una de las dos, salen los de la otra', () async {
    expect(await search('casa', saved: _BrokenSaved()), ['UFPS']);
    places.fail = true;
    expect(await search('casa'), ['Casa']);
    expect(await search('casa', saved: _BrokenSaved()), isEmpty);
  });

  test('sin texto no busca', () async {
    expect(await search('   '), isEmpty);
  });

  Future<Coordinates?> resolve(PlaceSuggestion s) async =>
      (await repo().resolve(s) as Ok<Coordinates?>).value;

  test('resolve pide el detalle solo si no hay coordenadas', () async {
    expect(
      await resolve(
        const PlaceSuggestion(name: 'UFPS', address: '', placeId: 'p1'),
      ),
      const Coordinates(8.24, -73.32),
    );
    expect(
      await resolve(
        const PlaceSuggestion(
          name: 'x',
          address: '',
          placeId: 'p1',
          position: Coordinates(1, 2),
        ),
      ),
      const Coordinates(1, 2),
    );
    expect(await resolve(const PlaceSuggestion(name: 'x', address: '')), null);
  });

  test('coordenadas de un texto o un enlace pegado', () async {
    Future<Coordinates?> from(String text) async =>
        (await repo().positionFromText(text) as Ok<Coordinates?>).value;
    expect(await from('8.24, -73.35'), const Coordinates(8.24, -73.35));
    expect(
      await from('https://www.google.com/maps/@8.25,-73.36,17z'),
      const Coordinates(8.25, -73.36),
    );
  });
}
