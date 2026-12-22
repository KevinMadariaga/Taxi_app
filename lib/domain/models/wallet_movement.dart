/// Tipo de un movimiento del saldo (`movimientos/{id}.tipo`).
enum WalletMovementType {
  recharge,
  bonus,
  commission,

  /// Primera carrera: registrada con $0 (RF-10).
  firstTrip,

  /// Abono por la carrera gratis de un cliente (spec 003).
  freeTripCredit,
  adjustment,

  /// Un tipo que esta versión de la app no conoce.
  other,
}

/// `conductores_estado/{uid}/movimientos/{id}`: lo escribe solo el servidor
/// y no se edita ni se borra (RF-5).
class WalletMovement {
  const WalletMovement({
    required this.id,
    required this.type,
    required this.amount,
    this.balanceAfter,
    this.tripId,
    this.tripFare,
    this.percentage,
    this.absorbedByRide = 0,
    this.reference,
    this.reason,
    this.createdAt,
    this.underReview = false,
  });

  final String id;
  final WalletMovementType type;

  /// En pesos, con signo: la comisión es negativa.
  final int amount;
  final int? balanceAfter;
  final String? tripId;

  /// Valor de la carrera sobre el que se calculó la comisión.
  final int? tripFare;

  /// Porcentaje de la comisión (10).
  final int? percentage;

  /// Parte de la comisión que no alcanzó el saldo y asume Ride (RF-21).
  final int absorbedByRide;

  /// Referencia de la recarga.
  final String? reference;

  /// Motivo del ajuste.
  final String? reason;
  final DateTime? createdAt;

  /// Cobro que quedó en $0 para revisión del administrador (RF-13).
  final bool underReview;
}
