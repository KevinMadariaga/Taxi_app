/// Reporte de un problema en un viaje (`reportes/{id}`), para el
/// administrador.
class TripReport {
  const TripReport({
    required this.id,
    this.fromDriver = false,
    this.driverName = '',
    this.reasons = const [],
    this.comment = '',
    this.createdAt,
    this.seen = false,
  });

  final String id;

  /// Lo mandó un conductor (versiones viejas); si no, un cliente sobre su
  /// conductor.
  final bool fromDriver;

  /// Del conductor reportado, como se llamaba en el viaje.
  final String driverName;
  final List<String> reasons;
  final String comment;
  final DateTime? createdAt;
  final bool seen;
}
