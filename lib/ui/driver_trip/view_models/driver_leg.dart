import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/core/trip_route_math.dart';

/// Tramo que maneja el conductor, hasta el cliente o hasta el destino: su ruta,
/// cuánto lleva recorrido y si ya llegó.
class DriverLeg {
  static const _math = TripRouteMath();

  /// Para reportar la llegada: la esquina o la otra acera valen, desde lejos no.
  static const _arrivalRadius = 100.0;

  /// Hasta aquí es el destino; más lejos se termina diciendo por qué.
  static const _destinationRadius = 150.0;

  /// A más de [_besideRadius] solo vale si recorrió buena parte del tramo: en
  /// un viaje corto se está a 150 m del destino sin haberse movido.
  static const _besideRadius = 60.0;
  static const _doneProgress = 0.6;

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

  /// Al cambiar de tramo no queda nada del anterior.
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

  /// [start], de dónde salió el tramo si se sabe: al reabrir la app a mitad de
  /// camino, contar desde [from] dejaba el avance en cero.
  void applyRoute(
    List<LatLng> points,
    LatLng from,
    LatLng to, {
    LatLng? start,
  }) {
    _full = _math.densifyPolyline(points);
    _index = 0;
    _from = from;
    _to = to;
    // En línea recta, igual que [measure]: en metros de ruta, una calle con
    // vueltas contaba como avance.
    final straight = math.max(
      _math.haversineMeters(from, to),
      start == null ? 0.0 : _math.haversineMeters(start, to),
    );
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

  /// En línea recta; `null` sin una de las dos ubicaciones.
  double? metersBetween(LatLng? driver, LatLng? target) =>
      driver == null || target == null
      ? null
      : _math.haversineMeters(driver, target);

  bool canReportArrival(LatLng? driver, LatLng? target) =>
      (metersBetween(driver, target) ?? double.infinity) <= _arrivalRadius;

  /// Termina en el destino. Sin las coordenadas del destino no hay con qué
  /// comparar; sin las del conductor, tendrá que decir por qué termina.
  bool isAtDestination(LatLng? driver, LatLng? target) {
    if (target == null) return true;
    final meters = metersBetween(driver, target);
    if (meters == null || meters > _destinationRadius) return false;
    return meters <= _besideRadius ||
        _startDistance == null ||
        progress >= _doneProgress;
  }
}
