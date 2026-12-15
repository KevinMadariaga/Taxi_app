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

  /// Más lejos del camino ya es un desvío, no ruido del GPS.
  static const _offRouteMeters = 40.0;

  /// Lo que falta, desde el conductor.
  List<LatLng> route = const [];
  double? distanceMeters;
  Duration? eta;
  double heading = 0;

  /// De 0 a 1.
  double progress = 0;

  /// La ruta pedida, con un punto cada pocos metros, y hasta dónde va.
  List<LatLng> _full = const [];
  int _index = 0;
  LatLng? _from;
  LatLng? _to;
  double? _startDistance;

  /// Tomó otra calle: el camino trazado ya no sirve.
  bool offRoute = false;

  /// Pedir una ruta cuesta dinero: solo si no hay una hasta [to]. El avance se
  /// descuenta de la que ya se tiene.
  bool needsRoute(LatLng to) =>
      _full.length < 2 || _math.haversineMeters(_to!, to) > 20;

  /// Al cambiar de tramo no queda nada del anterior: su tiempo, casi cero,
  /// dejaba terminar el viaje al arrancar.
  void reset() {
    route = const [];
    distanceMeters = null;
    eta = null;
    progress = 0;
    offRoute = false;
    _full = const [];
    _index = 0;
    _from = null;
    _to = null;
    _startDistance = null;
  }

  void applyRoute(List<LatLng> points, LatLng from, LatLng to) {
    _full = _math.densifyPolyline(points);
    _index = 0;
    _from = from;
    _to = to;
    // En línea recta, igual que [measure]: en metros de ruta, una calle con
    // vueltas contaba como avance.
    final straight = _math.haversineMeters(from, to);
    if (straight > 0) _startDistance ??= straight;
    measure(from, to);
  }

  /// Avance con cada punto del GPS, sin pedir otra ruta.
  void measure(LatLng from, LatLng to) {
    final start = _startDistance;
    progress = start == null
        ? 0
        : ((start - _math.haversineMeters(from, to)) / start).clamp(0.0, 1.0);
    if (_full.length < 2) return;

    _index = _math.snapForwardToRoute(from, _full, _index).progressIndex;
    // Sin moverse de donde se pidió, otra sería igual aunque arranque lejos (un
    // parqueadero grande).
    offRoute =
        _math.haversineMeters(from, _from!) > 20 &&
        _math.haversineMeters(from, _full[_index]) > _offRouteMeters;
    // Sin ruta nueva todavía, se conserva lo último que se sabía.
    if (offRoute && distanceMeters != null) return;
    route = [from, ..._full.skip(_index + 1)];
    if (route.length < 2) route = [from, _full.last];
    distanceMeters = MapHelper.routeDistanceMeters(route);
    eta = etaForDistance(distanceMeters!);
    // Unos metros adelante: con el punto de al lado, el ruido del GPS lo
    // hacía girar.
    final ahead = route.length > 5 ? route[5] : route.last;
    if (_math.haversineMeters(from, ahead) > 5) {
      heading = _math.bearingBetween(from, ahead);
    }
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
