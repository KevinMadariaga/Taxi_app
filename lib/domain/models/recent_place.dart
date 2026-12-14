import 'coordinates.dart';

/// Destino que el cliente buscó hace poco (historial local del teléfono).
class RecentPlace {
  const RecentPlace({
    required this.name,
    required this.address,
    required this.position,
  });

  final String name;
  final String address;
  final Coordinates position;
}
