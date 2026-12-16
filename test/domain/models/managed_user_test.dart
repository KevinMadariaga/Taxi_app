import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import '../../../testing/fakes/fake_managed_user_repository.dart';

void main() {
  // 10 a. m. en Colombia.
  final now = DateTime.utc(2026, 12, 16, 15);
  DateTime inDays(int days) => now.add(Duration(days: days));

  test('estado: pendiente, activo o sin membresía', () {
    expect(
      fakeManagedDriver(requested: true).statusAt(now),
      DriverStatus.pending,
    );
    expect(
      fakeManagedDriver(expiresAt: inDays(3)).statusAt(now),
      DriverStatus.active,
    );
    expect(
      fakeManagedDriver(expiresAt: inDays(-1)).statusAt(now),
      DriverStatus.inactive,
    );
    // Activo que manda el comprobante para renovar.
    expect(
      fakeManagedDriver(
        expiresAt: inDays(3),
        requested: true,
        receiptUrl: 'https://c',
      ).statusAt(now),
      DriverStatus.pending,
    );
  });

  test('los días son de calendario en Colombia', () {
    // Vence hoy a las 11 p. m. en Colombia, ya mañana en UTC.
    final tonight = fakeManagedDriver(expiresAt: DateTime.utc(2026, 12, 17, 4));
    expect(tonight.membershipDaysLeft(now), 0);
    expect(membershipText(tonight, now), 'Vence hoy');
    expect(
      membershipText(fakeManagedDriver(expiresAt: inDays(5)), now),
      'Vence en 5 días',
    );
    expect(
      membershipText(fakeManagedDriver(expiresAt: inDays(-2)), now),
      'Venció hace 2 días',
    );
    expect(membershipText(fakeManagedDriver(), now), 'Sin membresía');
  });

  test('por vencer: solo las activas de los próximos 7 días', () {
    bool expiring(int days) =>
        fakeManagedDriver(expiresAt: inDays(days)).isExpiringAt(now);
    expect(expiring(7), isTrue);
    expect(expiring(8), isFalse);
    expect(expiring(-1), isFalse);
  });

  test('busca por nombre sin acentos, teléfono o placa', () {
    final driver = fakeManagedDriver(firstName: 'Íñigo');
    for (final query in ['inigo', 'ortiz', '3001234', 'abc1', 'ABC-123', '']) {
      expect(driver.matches(query), isTrue, reason: query);
    }
    expect(driver.matches('pedro'), isFalse);
    expect(driver.matches('999'), isFalse);
  });

  test('renovar antes de que venza suma a lo que falta', () {
    expect(
      membershipEnd(days: 30, now: now, currentEnd: inDays(5)),
      inDays(35),
    );
    expect(
      membershipEnd(days: 30, now: now, currentEnd: inDays(-5)),
      inDays(30),
    );
    expect(membershipEnd(days: 1, now: now), inDays(1));
  });
}
