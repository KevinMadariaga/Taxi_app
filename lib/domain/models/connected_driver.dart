import 'coordinates.dart';

/// Conductor conectado, tal como lo ve el cliente en el mapa.
class ConnectedDriver {
  const ConnectedDriver({
    required this.position,
    required this.isMoto,
    required this.seenAt,
  });

  final Coordinates position;
  final bool isMoto;

  /// Última señal de vida (`conductores_conectados/{uid}.updatedAt`).
  final DateTime seenAt;
}
