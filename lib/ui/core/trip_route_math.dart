import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/core/helpers/map_helper.dart';

/// Cuentas sobre la ruta del viaje: distancias, avance y punto más cercano.
class TripRouteMath {
  const TripRouteMath();

  // No delega en `MapHelper.distanceMeters` (Geolocator) a propósito: corre
  // cientos de veces por paso, dentro del timer de 50 ms de `DriverMovement`,
  // y ese costo extra frenaba el vehículo en pantalla.
  double haversineMeters(LatLng a, LatLng b) {
    const earthRadius = 6371000.0;
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLng = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);

    final h =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
    return earthRadius * c;
  }

  double polylineDistanceMeters(List<LatLng> points) {
    if (points.length < 2) return 0;
    var total = 0.0;
    for (var i = 1; i < points.length; i++) {
      total += haversineMeters(points[i - 1], points[i]);
    }
    return total;
  }

  int nearestPointIndex(LatLng current, List<LatLng> polyline) {
    if (polyline.isEmpty) return 0;
    var bestIndex = 0;
    var bestDistance = double.infinity;

    for (var i = 0; i < polyline.length; i++) {
      final nextDistance = haversineMeters(current, polyline[i]);
      if (nextDistance < bestDistance) {
        bestDistance = nextDistance;
        bestIndex = i;
      }
    }
    return bestIndex;
  }

  /// Densifica `points` insertando puntos intermedios cada `stepMeters` (~6m
  /// por defecto): una ruta real de Directions/OSRM trae vértices espaciados
  /// de forma irregular (a veces cientos de metros), y snap-to-route/heading
  /// necesitan resolución fina y regular para no "cortar camino".
  List<LatLng> densifyPolyline(List<LatLng> points, {double stepMeters = 6.0}) {
    if (points.length < 2) return points;
    final dense = <LatLng>[points.first];

    for (var i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final segment = haversineMeters(a, b);
      if (segment <= stepMeters) {
        dense.add(b);
        continue;
      }

      final steps = (segment / stepMeters).floor();
      for (var s = 1; s <= steps; s++) {
        final t = s / (steps + 1);
        dense.add(
          LatLng(
            a.latitude + (b.latitude - a.latitude) * t,
            a.longitude + (b.longitude - a.longitude) * t,
          ),
        );
      }
      dense.add(b);
    }

    return dense;
  }

  /// Índice más cercano a `current` en `source`, sin retroceder nunca por
  /// debajo de `progressIndex` (evita que la ruta restante "salte hacia
  /// atrás" por ruido de GPS). Quien llama debe guardar el índice devuelto y
  /// pasarlo de vuelta en la próxima llamada — esta clase no mantiene estado.
  int nearestForwardIndex(
    LatLng current,
    List<LatLng> source,
    int progressIndex,
  ) {
    if (source.isEmpty) return 0;
    final nearest = nearestPointIndex(current, source);
    var next = progressIndex;
    if (nearest > next) next = nearest;
    if (next >= source.length) next = source.length - 1;
    return next;
  }

  /// Puntos de ruta restantes desde `current` hacia adelante, junto con el
  /// nuevo `progressIndex` (monótono no-decreciente).
  ({List<LatLng> points, int progressIndex}) remainingRoutePoints(
    LatLng current,
    List<LatLng> source,
    int progressIndex,
  ) {
    if (source.length < 2) {
      return (points: source, progressIndex: progressIndex);
    }

    final nextProgress = nearestForwardIndex(current, source, progressIndex);
    final points = nextProgress >= source.length - 1
        ? <LatLng>[current, source.last]
        : <LatLng>[current, ...source.sublist(nextProgress + 1)];
    return (points: points, progressIndex: nextProgress);
  }

  /// Distancia (m) de `point` al vértice más cercano de `polyline` — no al
  /// segmento; suficiente porque la ruta ya viene densificada cada ~6m.
  double nearestVertexDistanceMeters(LatLng point, List<LatLng> polyline) {
    if (polyline.length < 2) return double.infinity;
    var min = double.infinity;
    for (final pt in polyline) {
      final d = haversineMeters(point, pt);
      if (d < min) min = d;
    }
    return min;
  }

  /// Ajusta `target` al punto de `source` más cercano dentro de una ventana
  /// hacia adelante desde `progressIndex` (evita que el marcador "corte
  /// camino" fuera de la polilínea real cuando el GPS crudo se desvía un
  /// poco). Si el punto más cercano en la ventana está a más de
  /// `maxSnapDistanceMeters`, devuelve `target` sin ajustar (asume que la
  /// polilínea ya no es representativa, p.ej. desvío real de ruta).
  ({LatLng point, int progressIndex}) snapForwardToRoute(
    LatLng target,
    List<LatLng> source,
    int progressIndex, {
    int lookaheadPoints = 240,
    double maxSnapDistanceMeters = 80,
  }) {
    if (source.length < 2) {
      return (point: target, progressIndex: progressIndex);
    }

    final start = progressIndex.clamp(0, source.length - 1);
    final end = (start + lookaheadPoints) < source.length
        ? (start + lookaheadPoints)
        : (source.length - 1);
    var nearest = start;
    var best = double.infinity;

    for (var i = start; i <= end; i++) {
      final dist = haversineMeters(target, source[i]);
      if (dist < best) {
        best = dist;
        nearest = i;
      }
    }

    if (best > maxSnapDistanceMeters) {
      return (point: target, progressIndex: progressIndex);
    }

    final next = nearest > progressIndex ? nearest : progressIndex;
    return (point: source[next], progressIndex: next);
  }

  double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Bearing in degrees from point [a] to [b]. 0 = north, 90 = east.
  double bearingBetween(LatLng a, LatLng b) => MapHelper.bearingDegrees(a, b);
}
