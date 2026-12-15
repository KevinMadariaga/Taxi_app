import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/core/trip_route_math.dart';

/// Tramo que maneja el conductor, hasta el cliente o hasta el destino: su ruta,
/// cuánto lleva recorrido y si ya puede cerrarlo.
class DriverLeg {
  static const _math = TripRouteMath();

  /// Para reportar la llegada: evita reportarla desde lejos.
  static const _arrivalRadius = 50.0;

  /// Para terminar: cubre parar en la portería, la esquina o la otra acera.
  static const _finishRadius = 60.0;
  static const _finishEta = Duration(minutes: 5);
  static const _finishProgress = 0.6;

  /// Con un tramo más corto el porcentaje no dice nada: pasa al reabrir la app
  /// ya cerca del destino.
  static const _minMeasurable = 200.0;

  List<LatLng> route = const [];
  double? distanceMeters;
  Duration? eta;
  double heading = 0;

  /// De 0 a 1.
  double progress = 0;

  LatLng? _lastFrom;
  LatLng? _lastTo;
  double? _startDistance;

  /// Solo cada 20 m: pedir una ruta con cada punto del GPS cuesta dinero.
  bool needsRoute(LatLng from, LatLng to) =>
      _lastFrom == null ||
      _lastTo == null ||
      _math.haversineMeters(_lastFrom!, from) > 20 ||
      _math.haversineMeters(_lastTo!, to) > 20;

  /// Al cambiar de tramo no queda nada del anterior: su tiempo, casi cero,
  /// dejaba terminar el viaje al arrancar.
  void reset() {
    route = const [];
    distanceMeters = null;
    eta = null;
    progress = 0;
    _lastFrom = null;
    _lastTo = null;
    _startDistance = null;
  }

  void applyRoute(List<LatLng> points, LatLng from, LatLng to) {
    route = points;
    distanceMeters = MapHelper.routeDistanceMeters(points);
    eta = etaForDistance(distanceMeters!);

    // En línea recta, igual que [measure]: en metros de ruta, una calle con
    // vueltas contaba como avance.
    final straight = _math.haversineMeters(from, to);
    if (straight > 0) _startDistance ??= straight;
    measure(from, to);

    final nearest = _math.nearestPointIndex(from, points);
    final ahead = nearest < points.length - 1 ? nearest + 1 : nearest;
    heading = _math.bearingBetween(from, points[ahead]);
    _lastFrom = from;
    _lastTo = to;
  }

  /// Avance con cada punto del GPS, sin pedir otra ruta.
  void measure(LatLng from, LatLng to) {
    final start = _startDistance;
    progress = start == null
        ? 0
        : ((start - _math.haversineMeters(from, to)) / start).clamp(0.0, 1.0);
  }

  bool canReportArrival(LatLng? driver, LatLng? target) =>
      driver != null &&
      target != null &&
      _math.haversineMeters(driver, target) <= _arrivalRadius;

  bool canFinish(LatLng? driver, LatLng? target) {
    // Sin coordenadas del destino no van a llegar nunca: se deja terminar,
    // o el conductor tendría que cancelar un viaje que sí hizo.
    if (target == null) return true;
    // Sin la del conductor se espera al próximo punto del GPS: terminar es
    // cobrar.
    if (driver == null) return false;
    return canFinishWith(
      distance: _math.haversineMeters(driver, target),
      eta: eta,
      progress: progress,
      measurable: (_startDistance ?? 0) > _minMeasurable,
    );
  }

  /// Estar cerca no basta: en un viaje corto se cumple sin haberse movido. Por
  /// eso además se exige haber recorrido buena parte del tramo.
  static bool canFinishWith({
    required double distance,
    required Duration? eta,
    required double progress,
    required bool measurable,
  }) {
    final inRadius = distance <= _finishRadius;
    if (!measurable) return inRadius;
    final near = inRadius || (eta != null && eta <= _finishEta);
    return near && progress >= _finishProgress;
  }
}
