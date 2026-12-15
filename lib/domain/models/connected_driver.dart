import 'coordinates.dart';

/// Conductor conectado, tal como lo ve el cliente en el mapa.
class ConnectedDriver {
  const ConnectedDriver({
    required this.id,
    required this.position,
    required this.isMoto,
    required this.seenAt,
  });

  /// Radio único: conductores que ve el cliente, solicitudes que ve el
  /// conductor y a quién se avisa. El servidor usa el mismo
  /// (`RADIO_REPARTO_METROS` en functions/busqueda.js).
  static const double visibleMeters = 4000;

  /// Con la app minimizada el conductor no envía nada, pero sigue conectado y
  /// recibiendo avisos: se muestra un rato en su última posición.
  static const Duration freshness = Duration(minutes: 30);

  final String id;
  final Coordinates position;
  final bool isMoto;

  /// Última señal de vida (`conductores_conectados/{uid}.updatedAt`).
  final DateTime seenAt;
}
