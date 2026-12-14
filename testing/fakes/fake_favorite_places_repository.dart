import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/result.dart';

/// [FavoritePlacesRepository] en memoria. Con [failWith] todo falla.
class FakeFavoritePlacesRepository implements FavoritePlacesRepository {
  FakeFavoritePlacesRepository({List<FavoritePlace>? places})
    : places = places ?? [];

  final List<FavoritePlace> places;
  Exception? failWith;
  int _nextId = 1;

  @override
  Future<Result<List<FavoritePlace>>> getAll() async =>
      failWith != null ? Result.error(failWith!) : Result.ok(List.of(places));

  @override
  Future<Result<String>> add({
    required String name,
    required String address,
    required Coordinates position,
  }) async {
    if (failWith != null) return Result.error(failWith!);
    final id = 'fav${_nextId++}';
    places.insert(
      0,
      FavoritePlace(id: id, name: name, address: address, position: position),
    );
    return Result.ok(id);
  }

  @override
  Future<Result<void>> remove(String id) async {
    if (failWith != null) return Result.error(failWith!);
    places.removeWhere((p) => p.id == id);
    return const Result.ok(null);
  }
}
