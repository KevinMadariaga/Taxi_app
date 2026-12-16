enum PendingTripKind {
  /// Pedido para más tarde: todavía no busca conductor.
  scheduled,

  /// Sigue buscando con "Avísame", sin el cliente en la pantalla.
  searching,

  /// Apareció conductor mientras el cliente no estaba mirando.
  driverFound,
}

/// Un viaje del cliente que sigue andando mientras él está en el inicio.
class PendingTrip {
  const PendingTrip({
    required this.id,
    required this.kind,
    this.destination = '',
    this.scheduledFor,
  });

  final String id;
  final PendingTripKind kind;
  final String destination;
  final DateTime? scheduledFor;
}
