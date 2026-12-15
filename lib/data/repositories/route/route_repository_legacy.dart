import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/datos/repositorios/ruta_repository_impl.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/dominio/repositorios/ruta_repository.dart';
import 'package:taxi_app/core/services/map_service_adapter.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

import 'route_repository.dart';

// ponytail: delega en `RutaRepositoryImpl` (Directions/OSRM con curva de
// respaldo). Se reemplaza por un service propio con "Solicitud de viaje".
class RouteRepositoryLegacy implements RouteRepository {
  RouteRepositoryLegacy({
    RutaRepository? legacy,
    Future<List<LatLng>> Function(LatLng from, LatLng to)? roadPolyline,
  }) : _legacy = legacy ?? RutaRepositoryImpl(),
       _roadPolyline = roadPolyline ?? const MapService().getRoutePolyline;

  final RutaRepository _legacy;
  final Future<List<LatLng>> Function(LatLng from, LatLng to) _roadPolyline;

  @override
  Future<Result<List<Coordinates>>> traceRoad(
    Coordinates from,
    Coordinates to,
  ) async {
    try {
      final points = await _roadPolyline(
        LatLng(from.latitude, from.longitude),
        LatLng(to.latitude, to.longitude),
      );
      if (points.isEmpty) return Result.error(Exception('Sin ruta por calle'));
      return Result.ok([
        for (final p in points) Coordinates(p.latitude, p.longitude),
      ]);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'route: traza del conductor');
      return Result.error(Exception(e.toString()));
    }
  }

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
