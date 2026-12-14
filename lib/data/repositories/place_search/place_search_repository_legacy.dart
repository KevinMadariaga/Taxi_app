import 'package:taxi_app/caracteristicas/seleccion_destino/datos/repositorios/lugares_repository_impl.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/datos/repositorios/ubicaciones_repository_impl.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/casos_uso/buscar_destinos_usecase.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/casos_uso/extraer_ubicacion_desde_texto_usecase.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/lugares_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

import 'place_search_repository.dart';

// ponytail: delega en la búsqueda de `seleccion_destino` (legacy: lugares
// guardados + Google Places vía Cloud Function). Se reemplaza por un service
// propio cuando se migre esa feature.
class PlaceSearchRepositoryLegacy implements PlaceSearchRepository {
  PlaceSearchRepositoryLegacy({
    BuscarDestinosUseCase? search,
    LugaresRepository? places,
    ExtraerUbicacionDesdeTextoUseCase fromText =
        const ExtraerUbicacionDesdeTextoUseCase(),
  }) : _places = places ?? LugaresRepositoryImpl(),
       _fromText = fromText,
       _search =
           search ??
           BuscarDestinosUseCase(
             UbicacionesRepositoryImpl(),
             places ?? LugaresRepositoryImpl(),
           );

  final BuscarDestinosUseCase _search;
  final LugaresRepository _places;
  final ExtraerUbicacionDesdeTextoUseCase _fromText;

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
  Future<Result<List<PlaceSuggestion>>> search(String query) =>
      _guard(() async {
        final found = await _search(query);
        return [
          for (final u in found)
            PlaceSuggestion(
              name: u.nombre.isNotEmpty ? u.nombre : u.direccion,
              address: u.direccion,
              placeId: u.placeId,
              position: u.position == null
                  ? null
                  : Coordinates(u.position!.latitude, u.position!.longitude),
            ),
        ];
      });

  @override
  Future<Result<Coordinates?>> resolve(PlaceSuggestion suggestion) =>
      _guard(() async {
        if (suggestion.position case final p?) return p;
        final id = suggestion.placeId;
        if (id == null) return null;
        final detail = await _places.detalle(id);
        final p = detail?.position;
        return p == null ? null : Coordinates(p.latitude, p.longitude);
      });

  @override
  Future<Result<Coordinates?>> positionFromText(String text) =>
      _guard(() async {
        final p = await _fromText(text);
        return p == null ? null : Coordinates(p.latitude, p.longitude);
      });
}
