import 'coordinates.dart';

/// Conductor conectado y disponible (`conductores_conectados/{uid}`).
class NearbyDriver {
  const NearbyDriver({required this.id, required this.position});

  final String id;
  final Coordinates position;
}
