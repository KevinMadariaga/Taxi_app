import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/seleccion_destino/datos/repositorios/ubicaciones_repository_impl.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/entidades/ubicacion_entity.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/ubicaciones_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/result.dart';

import 'favorite_places_repository.dart';

// ponytail: delega en el repositorio de `seleccion_destino` (legacy), que
// también usa la pantalla de elegir destino. Se reemplaza por un service
// propio cuando se migre esa feature.
class FavoritePlacesRepositoryLegacy implements FavoritePlacesRepository {
  FavoritePlacesRepositoryLegacy({UbicacionesRepository? legacy})
    : _legacy = legacy ?? UbicacionesRepositoryImpl();

  final UbicacionesRepository _legacy;

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      // `UbicacionesRepositoryImpl` lanza `StateError` sin sesión.
      return Result.error(Exception(e.toString()));
    }
  }

  static FavoritePlace toFavoritePlace(UbicacionEntity e) => FavoritePlace(
    id: e.id ?? '',
    name: e.nombre.isNotEmpty ? e.nombre : 'Favorito',
    address: e.direccion.isNotEmpty ? e.direccion : e.nombre,
    position: e.position == null
        ? null
        : Coordinates(e.position!.latitude, e.position!.longitude),
  );

  @override
  Future<Result<List<FavoritePlace>>> getAll() => _guard(
    () async => (await _legacy.favoritos()).map(toFavoritePlace).toList(),
  );

  @override
  Future<Result<String>> add({
    required String name,
    required String address,
    required Coordinates position,
  }) => _guard(
    () => _legacy.guardarFavorito(
      nombre: name,
      direccion: address,
      ubicacion: LatLng(position.latitude, position.longitude),
      tipo: 'Favorito',
    ),
  );

  @override
  Future<Result<void>> remove(String id) =>
      _guard(() => _legacy.eliminarFavorito(id));
}
