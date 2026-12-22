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

  group('CommissionProgram (RF-64, RF-70, RF-72)', () {
    final past = now.subtract(const Duration(hours: 1));
    final future = now.add(const Duration(hours: 1));

    test('sin entrada en vigor ni fecha de prueba: no rige', () {
      expect(
        CommissionProgram.none.activeFor(DriverStatus.empty, now),
        isFalse,
      );
    });

    test('rige desde la entrada en vigor', () {
      expect(
        CommissionProgram(startsAt: past).activeFor(DriverStatus.empty, now),
        isTrue,
      );
      expect(
        CommissionProgram(startsAt: future).activeFor(DriverStatus.empty, now),
        isFalse,
      );
    });

    test('antes, solo con su propia fecha de prueba ya pasada (D-18)', () {
      expect(
        CommissionProgram.none.activeFor(DriverStatus(testerSince: past), now),
        isTrue,
      );
      expect(
        CommissionProgram.none.activeFor(
          DriverStatus(testerSince: future),
          now,
        ),
        isFalse,
      );
    });

    test('nextChange: la fecha futura más cercana o null (CA-55)', () {
      final later = now.add(const Duration(days: 2));
      expect(
        CommissionProgram(
          startsAt: later,
        ).nextChange(DriverStatus(testerSince: future), now),
        future,
      );
      expect(
        CommissionProgram(
          startsAt: future,
        ).nextChange(DriverStatus(testerSince: later), now),
        future,
      );
      expect(
        CommissionProgram(
          startsAt: past,
        ).nextChange(DriverStatus(testerSince: past), now),
        isNull,
      );
      expect(
        CommissionProgram.none.nextChange(DriverStatus.empty, now),
        isNull,
      );
    });

    test(
      'membershipOver: con el fin de la membresía o la entrada en vigor',
      () {
        expect(CommissionProgram.none.membershipOver(now), isFalse);
        expect(
          CommissionProgram(membershipEndedAt: past).membershipOver(now),
          isTrue,
        );
        expect(
          CommissionProgram(membershipEndedAt: future).membershipOver(now),
          isFalse,
        );
        expect(CommissionProgram(startsAt: past).membershipOver(now), isTrue);
      },
    );
  });
}
