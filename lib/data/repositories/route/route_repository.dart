import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

/// Rutas por calle entre dos puntos.
abstract class RouteRepository {
  /// Siempre trae un trazado: si no hay ruta real, una aproximada.
  Future<Result<RouteInfo>> trace(Coordinates from, Coordinates to);
}
