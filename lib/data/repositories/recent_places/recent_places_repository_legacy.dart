import 'package:taxi_app/caracteristicas/seleccion_destino/datos/repositorios/historial_destinos_repository_impl.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/entidades/ubicacion_entity.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/historial_destinos_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

import 'recent_places_repository.dart';

// ponytail: delega en el historial de `seleccion_destino` (legacy,
// SharedPreferences `historial_destinos_$uid`). Se reemplaza por un service propio cuando se migre esa feature.
class RecentPlacesRepositoryLegacy implements RecentPlacesRepository {
  RecentPlacesRepositoryLegacy({HistorialDestinosRepository? legacy})
    : _legacy = legacy ?? HistorialDestinosRepositoryImpl();

  final HistorialDestinosRepository _legacy;

  @override
  Future<Result<List<RecentPlace>>> getRecent() async {
    try {
      final entries = await _legacy.obtener();
      return Result.ok([
        for (final e in entries)
          if (e.position case final p?)
            RecentPlace(
              name: e.nombre.isNotEmpty ? e.nombre : e.direccion,
              address: e.direccion,
              position: Coordinates(p.latitude, p.longitude),
            ),
      ]);
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }

  @override
  Future<Result<void>> add(RecentPlace place) async {
    try {
      await _legacy.registrar(
        UbicacionEntity(
          nombre: place.name,
          direccion: place.address,
          position: LatLng(place.position.latitude, place.position.longitude),
          tipo: 'reciente',
        ),
      );
      return const Result.ok(null);
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }
}
