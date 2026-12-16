import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

/// Rutas por calle entre dos puntos. Si los servicios de rutas no responden
/// llega una línea recta: solo los dos puntos.
abstract class RouteRepository {
  /// El trazado y su distancia.
  Future<Result<RouteInfo>> trace(Coordinates from, Coordinates to);

  /// Solo los puntos, para el seguimiento y la vista previa del conductor.
  Future<Result<List<Coordinates>>> traceRoad(Coordinates from, Coordinates to);
}
