import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';

void main() {
  final now = DateTime(2026, 12, 21, 10);

  group('DriverStatus (spec 001 RF-2, RF-22)', () {
    test('sin documento: sin validar y no puede recibir', () {
      const status = DriverStatus.empty;
      expect(status.identity, IdentityState.unverified);
      expect(status.balance, 0);
      expect(status.canReceive(now), isFalse);
    });

    test('validado con \$0 puede recibir: el saldo no cuenta', () {
      const status = DriverStatus(identity: IdentityState.verified);
      expect(status.canReceive(now), isTrue);
    });

    test('ninguna otra identidad recibe, aunque tenga saldo', () {
      for (final identity in IdentityState.values) {
        if (identity == IdentityState.verified) continue;
        expect(
          DriverStatus(identity: identity, balance: 50000).canReceive(now),
          isFalse,
          reason: '$identity',
        );
      }
    });

    test('deshabilitado o en pausa no recibe; con la pausa vencida sí', () {
      const disabled = DriverStatus(
        identity: IdentityState.verified,
        disabled: true,
      );
      final paused = DriverStatus(
        identity: IdentityState.verified,
        pausedUntil: now.add(const Duration(minutes: 5)),
      );
      final pauseOver = DriverStatus(
        identity: IdentityState.verified,
        pausedUntil: now.subtract(const Duration(minutes: 5)),
      );
      expect(disabled.canReceive(now), isFalse);
      expect(paused.canReceive(now), isFalse);
      expect(pauseOver.canReceive(now), isTrue);
    });

    test('intentos que le quedan, nunca menos de 0', () {
      expect(DriverStatus.empty.attemptsLeft, 3);
      expect(const DriverStatus(attemptsUsed: 1).attemptsLeft, 2);
      expect(const DriverStatus(attemptsUsed: 4).attemptsLeft, 0);
    });

    test('aviso de saldo bajo con \$1.999, no con \$2.000', () {
      const low = DriverStatus(firstTripPending: false, balance: 1999);
      const enough = DriverStatus(firstTripPending: false, balance: 2000);
      expect(low.lowBalance, isTrue);
      expect(enough.lowBalance, isFalse);
    });

    test('sin aviso de saldo bajo en la primera carrera', () {
      expect(const DriverStatus(balance: 0).lowBalance, isFalse);
    });
  });

  group('CommissionProgram (D-7, RF-64)', () {
    test('sin entrada en vigor ni grupo de prueba: no rige', () {
      expect(CommissionProgram.none.activeFor('d1', now), isFalse);
    });

    test('rige desde la entrada en vigor', () {
      final program = CommissionProgram(
        startsAt: now.subtract(const Duration(minutes: 1)),
      );
      expect(program.activeFor('d1', now), isTrue);
      expect(
        CommissionProgram(
          startsAt: now.add(const Duration(minutes: 1)),
        ).activeFor('d1', now),
        isFalse,
      );
    });

    test('antes, solo para el grupo de prueba', () {
      final program = CommissionProgram(
        testers: {'d1': now.subtract(const Duration(hours: 1))},
      );
      expect(program.activeFor('d1', now), isTrue);
      expect(program.activeFor('d2', now), isFalse);
    });
  });
}
