import 'coordinates.dart';

/// Ruta entre dos puntos: el trazado (por calles si se pudo, una
/// línea recta si no) y su distancia.
class RouteInfo {
  const RouteInfo({required this.points, required this.distanceKm});

  final List<Coordinates> points;
  final double distanceKm;
}
