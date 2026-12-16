/// Pago de una membresía, guardado al aprobar o renovar. No se edita ni se
/// borra.
class MembershipPayment {
  const MembershipPayment({
    required this.id,
    required this.driverId,
    required this.driverName,
    required this.days,
    required this.amount,
    this.receiptUrl = '',
    this.paidAt,
  });

  final String id;
  final String driverId;
  final String driverName;
  final int days;

  /// En pesos; 0 si fue una cortesía.
  final int amount;
  final String receiptUrl;

  /// `null` mientras el servidor no le pone la hora.
  final DateTime? paidAt;
}

/// Hasta cuándo queda una membresía de [days] días: renovar antes de que venza
/// suma a lo que falta, no lo pierde.
DateTime membershipEnd({
  required int days,
  required DateTime now,
  DateTime? currentEnd,
}) {
  final from = currentEnd != null && currentEnd.isAfter(now) ? currentEnd : now;
  return from.add(Duration(days: days));
}
