import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/route/route_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

import 'route_repository.dart';

class RouteRepositoryFirebase implements RouteRepository {
  RouteRepositoryFirebase({required RouteService service}) : _service = service;

  final RouteService _service;

  @override
  Future<Result<List<Coordinates>>> traceRoad(
    Coordinates from,
    Coordinates to,
  ) async {
    try {
      final points = await _service.roadPoints(from, to);
      if (points.isEmpty) return Result.error(Exception('Sin ruta por calle'));
      return Result.ok(points);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'route_repository');
      return Result.error(Exception(e.toString()));
    }
  }

  @override
  Future<Result<RouteInfo>> trace(Coordinates from, Coordinates to) async {
    switch (await traceRoad(from, to)) {
      case Error(:final error):
        return Result.error(error);
      case Ok(value: final points):
        var meters = 0.0;
        for (var i = 1; i < points.length; i++) {
          meters += points[i - 1].distanceTo(points[i]);
        }
        return Result.ok(RouteInfo(points: points, distanceKm: meters / 1000));
    }
  }
}
