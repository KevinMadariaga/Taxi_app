/// Dónde le pagan al conductor por Nequi o transferencia
/// (`usuarios/{uid}.pagos`, copiado a `solicitudes/{id}.conductor.pagos` al
/// aceptar: el cliente no puede leer el perfil del conductor).
class PaymentAccounts {
  const PaymentAccounts({this.nequi = '', this.bank = '', this.account = ''});

  factory PaymentAccounts.fromMap(Object? data) {
    if (data is! Map) return const PaymentAccounts();
    String text(String key) => '${data[key] ?? ''}'.trim();
    return PaymentAccounts(
      nequi: text('nequi'),
      bank: text('banco'),
      account: text('cuenta'),
    );
  }

  /// Celular de Nequi.
  final String nequi;
  final String bank;

  /// Número de cuenta, celular o llave del banco.
  final String account;

  bool get isEmpty => nequi.isEmpty && account.isEmpty;

  Map<String, String> toMap() => {
    'nequi': nequi.trim(),
    'banco': bank.trim(),
    'cuenta': account.trim(),
  };

  /// Número al que se transfiere con [method] (`Nequi` o `Transferencia`);
  /// `null` en efectivo o si el conductor no lo registró.
  String? numberFor(String method) {
    final lower = method.toLowerCase();
    final number = lower.contains('nequi')
        ? nequi
        : lower.contains('transfer') || lower.contains('banco')
        ? account
        : '';
    return number.isEmpty ? null : number;
  }
}
