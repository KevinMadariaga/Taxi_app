import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

/// [RouteRepository] en memoria: línea recta de [distanceKm].
class FakeRouteRepository implements RouteRepository {
  /// Hasta que termine, la red no responde.
  Future<void>? hold;

  FakeRouteRepository({this.distanceKm = 3});

  double distanceKm;
  int traces = 0;

  @override
  Future<Result<RouteInfo>> trace(Coordinates from, Coordinates to) async {
    traces++;
    return Result.ok(RouteInfo(points: [from, to], distanceKm: distanceKm));
  }

  /// Veces que se pidió una ruta por calle.
  int roadTraces = 0;

  /// `false` = no hay ruta por calle.
  bool hasRoad = true;

  @override
  Future<Result<List<Coordinates>>> traceRoad(
    Coordinates from,
    Coordinates to,
  ) async {
    await hold;
    roadTraces++;
    return hasRoad
        ? Result.ok([from, Coordinates(from.latitude, to.longitude), to])
        : Result.error(Exception('Sin ruta'));
  }
}
