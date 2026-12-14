import 'coordinates.dart';

/// Recogida o destino de un viaje: punto, nombre corto y dirección.
class TripStop {
  const TripStop({
    required this.position,
    required this.name,
    required this.address,
  });

  final Coordinates position;
  final String name;
  final String address;
}
