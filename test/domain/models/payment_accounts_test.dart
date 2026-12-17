import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';

void main() {
  test('da el número según el método de pago', () {
    final p = PaymentAccounts.fromMap({
      'nequi': ' 3001234567 ',
      'banco': 'Bancolombia',
      'cuenta': '@laura',
    });
    expect(p.numberFor('Nequi'), '3001234567');
    expect(p.numberFor('Transferencia'), '@laura');
    expect(p.numberFor('Efectivo'), isNull);
    expect(const PaymentAccounts(bank: 'X').numberFor('Transferencia'), isNull);
    expect(PaymentAccounts.fromMap(null).isEmpty, isTrue);
  });
}
