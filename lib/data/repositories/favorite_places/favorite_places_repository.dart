import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/result.dart';

/// Lugares favoritos del usuario con sesión iniciada.
abstract class FavoritePlacesRepository {
  /// Más recientes primero.
  Future<Result<List<FavoritePlace>>> getAll();

  /// Devuelve el id del favorito creado.
  Future<Result<String>> add({
    required String name,
    required String address,
    required Coordinates position,
  });

  Future<Result<void>> remove(String id);
}
