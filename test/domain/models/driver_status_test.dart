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

    test('validado y activado con \$0 puede recibir: el saldo no cuenta', () {
      const status = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
      );
      expect(status.canReceive(now), isTrue);
    });

    test(
      '004 RF-19: validado sin activar o activado sin validar no recibe',
      () {
        expect(
          const DriverStatus(identity: IdentityState.verified).canReceive(now),
          isFalse,
        );
        expect(const DriverStatus(isActivated: true).canReceive(now), isFalse);
      },
    );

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
        isActivated: true,
        disabled: true,
      );
      final paused = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        pausedUntil: now.add(const Duration(minutes: 5)),
      );
      final pauseOver = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        pausedUntil: now.subtract(const Duration(minutes: 5)),
      );
      expect(disabled.canReceive(now), isFalse);
      expect(paused.canReceive(now), isFalse);
      expect(pauseOver.canReceive(now), isTrue);
    });

    test('004 RF-19: con la exigencia de tarjeta, sin la marca no recibe', () {
      const ready = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
      );
      const withCard = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        cardInUse: true,
      );
      expect(ready.canReceive(now), isTrue);
      expect(ready.canReceive(now, requiresCard: true), isFalse);
      expect(withCard.canReceive(now, requiresCard: true), isTrue);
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

  group('registro de conductor (004 D-15, RF-25)', () {
    const verified = IdentityState.verified;

    test('sin documento: sin registro y rol de conductor', () {
      expect(DriverStatus.empty.registrationState, RegistrationState.none);
      expect(DriverStatus.empty.accountRole, AccountRole.driver);
    });

    test('activado: aprobado, aunque tenga datos viejos del registro', () {
      const status = DriverStatus(
        identity: verified,
        isActivated: true,
        registration: DriverRegistration(pending: false),
      );
      expect(status.registrationState, RegistrationState.approved);
    });

    test('pendiente: en revisión', () {
      const status = DriverStatus(
        identity: verified,
        registration: DriverRegistration(pending: true),
      );
      expect(status.registrationState, RegistrationState.pending);
    });

    test('rechazado: por corregir, con el motivo', () {
      const status = DriverStatus(
        identity: verified,
        registration: DriverRegistration(
          rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
        ),
      );
      expect(status.registrationState, RegistrationState.rejected);
      expect(status.registration!.rejection!.reason, 'Placa');
    });

    test('validado sin registro pendiente ni rechazo: por enviar', () {
      const status = DriverStatus(
        identity: verified,
        registration: DriverRegistration(),
      );
      expect(status.registrationState, RegistrationState.unconfirmed);
      expect(
        const DriverStatus(identity: verified).registrationState,
        RegistrationState.unconfirmed,
      );
    });

    test('enviado antes de validarse: en revisión con las fotos, no por '
        'enviar', () {
      final sent = DriverRegistration(submittedAt: DateTime(2026, 12, 22));
      for (final identity in [
        IdentityState.unverified,
        IdentityState.inReview,
        IdentityState.rejected,
      ]) {
        expect(
          DriverStatus(
            identity: identity,
            registration: sent,
          ).registrationState,
          RegistrationState.pending,
          reason: '$identity',
        );
      }
      // Bloqueada: nadie lo revisará; ni reenviar ni "en revisión" (RF-32).
      expect(
        DriverStatus(
          identity: IdentityState.blocked,
          registration: sent,
        ).registrationState,
        RegistrationState.blocked,
      );
      // Validado en modo cliente (RF-16): salió de la lista, por enviar.
      expect(
        DriverStatus(identity: verified, registration: sent).registrationState,
        RegistrationState.unconfirmed,
      );
    });

    test('rechazado "por los datos" y después la identidad bloqueada: '
        'bloqueado (respuesta 30)', () {
      const rejected = DriverRegistration(
        rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
      );
      expect(
        const DriverStatus(
          identity: IdentityState.blocked,
          registration: rejected,
        ).registrationState,
        RegistrationState.blocked,
      );
      for (final identity in [
        IdentityState.unverified,
        IdentityState.inReview,
        IdentityState.rejected,
        verified,
      ]) {
        expect(
          DriverStatus(
            identity: identity,
            registration: rejected,
          ).registrationState,
          RegistrationState.rejected,
          reason: '$identity',
        );
      }
    });

    test('sin validar y sin nada más: sin registro', () {
      for (final identity in IdentityState.values) {
        if (identity == verified) continue;
        expect(
          DriverStatus(identity: identity).registrationState,
          RegistrationState.none,
          reason: '$identity',
        );
      }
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
