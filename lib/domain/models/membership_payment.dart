/// Pago de una membresía, guardado al aprobar o renovar. No se edita ni se
/// borra.
class MembershipPayment {
  const MembershipPayment({
    required this.id,
    required this.days,
    required this.amount,
    this.receiptUrl = '',
    this.paidAt,
  });

  final String id;
  final int days;

  /// En pesos; 0 si fue una cortesía.
  final int amount;
  final String receiptUrl;

  /// `null` mientras el servidor no le pone la hora.
  final DateTime? paidAt;
}
