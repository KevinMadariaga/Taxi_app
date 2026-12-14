import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/ruta_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/repositorios/ruta_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

import 'route_repository.dart';

// ponytail: delega en `RutaRepositoryImpl` (Directions/OSRM con curva de
// respaldo). Se reemplaza por un service propio con "Solicitud de viaje".
class RouteRepositoryLegacy implements RouteRepository {
  RouteRepositoryLegacy({RutaRepository? legacy})
    : _legacy = legacy ?? RutaRepositoryImpl();

  final RutaRepository _legacy;

  @override
  Future<Result<RouteInfo>> trace(Coordinates from, Coordinates to) async {
    try {
      final route = await _legacy.trazar(
        LatLng(from.latitude, from.longitude),
        LatLng(to.latitude, to.longitude),
      );
      return Result.ok(
        RouteInfo(
          points: [
            for (final p in route.puntos) Coordinates(p.latitude, p.longitude),
          ],
          distanceKm: route.distanciaKm,
        ),
      );
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }
}
