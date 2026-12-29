/// Estado de una recarga (`recargas/{referencia}.estado`).
enum RechargeStatus { pending, approved, rejected, expired, review }

/// `recargas/{referencia}`: un pago con Wompi. Lo crea y lo cambia solo el
/// servidor; el saldo se suma al aprobarse (RF-25).
class Recharge {
  const Recharge({
    required this.reference,
    required this.balance,
    required this.status,
    this.driverId = '',
    this.amountToPay = 0,
    this.paying = false,
    this.flags = const [],
    this.createdAt,
  });

  final String reference;

  /// `conductorId`: de quién es (lo usa el administrador).
  final String driverId;

  /// Saldo que recibe.
  final int balance;

  /// Lo que paga en Wompi: saldo + costo de transacción (RF-61).
  final int amountToPay;
  final RechargeStatus status;

  /// Wompi tiene un pago en curso (p. ej. PSE); si no, puede que solo se haya
  /// abierto la página.
  final bool paying;

  /// Marcas para el administrador (`monto_distinto`, `segunda_transaccion`,
  /// `revertida`, `cuenta_eliminada`, `aprobada_tarde`).
  final List<String> flags;
  final DateTime? createdAt;

  /// "En proceso": todavía no suma saldo (RF-27).
  bool get inProgress => status == RechargeStatus.pending;
}

/// Una de las recargas con el desglose del servidor (RF-24, RF-61).
class RechargeQuote {
  const RechargeQuote({
    required this.balance,
    required this.fee,
    required this.amountToPay,
  });

  final int balance;

  /// Costo de transacción.
  final int fee;
  final int amountToPay;
}
