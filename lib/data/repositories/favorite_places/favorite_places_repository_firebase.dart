import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/favorite_places/favorite_places_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'favorite_places_repository.dart';

class FavoritePlacesRepositoryFirebase implements FavoritePlacesRepository {
  FavoritePlacesRepositoryFirebase({
    required FirebaseAuthService auth,
    required FavoritePlacesFirestoreService service,
  }) : _auth = auth,
       _service = service;

  final FirebaseAuthService _auth;
  final FavoritePlacesFirestoreService _service;

  String get _uid =>
      _auth.currentUserId ??
      (throw const AppException('No hay usuario autenticado.'));

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }

  @override
  Future<Result<List<FavoritePlace>>> getAll() => _guard(
    () async => [
      for (final place in await _service.getAll(_uid, onlyFavorites: true))
        FavoritePlace(
          id: place.id,
          name: place.name.isEmpty ? 'Favorito' : place.name,
          address: place.address,
          position: place.position,
        ),
    ],
  );

  @override
  Future<Result<String>> add({
    required String name,
    required String address,
    required Coordinates position,
  }) => _guard(
    () => _service.add(_uid, name: name, address: address, position: position),
  );

  @override
  Future<Result<void>> remove(String id) =>
      _guard(() => _service.remove(_uid, id));
}
