import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';

void main() {
  final at = DateTime(2026, 12, 22, 9);

  DriverStatus photos({AccountRole role = AccountRole.driver}) => DriverStatus(
    identity: IdentityState.inReview,
    accountRole: role,
    submission: IdentitySubmission(id: 'e1', submittedAt: at),
  );

  final registration = DriverStatus(
    identity: IdentityState.verified,
    accountRole: AccountRole.client,
    registration: DriverRegistration(submittedAt: at, pending: true),
  );

  test('envío de fotos: con su rol y su fecha', () {
    final review = IdentityReview.of('c1', photos(role: AccountRole.client))!;
    expect(review.isRegistration, isFalse);
    expect(review.role, AccountRole.client);
    expect(review.submittedAt, at);
  });

  test('registro sin fotos: sin envío, siempre "Conductor" (RF-33)', () {
    expect(IdentityReview.of('d1', registration), isNull);
    final review = IdentityReview.registrationOf('d1', registration)!;
    expect(review.isRegistration, isTrue);
    expect(review.submission, isNull);
    expect(review.role, AccountRole.driver);
    expect(review.submittedAt, at);
  });

  test('registro: solo validado y pendiente', () {
    expect(
      IdentityReview.registrationOf(
        'd1',
        const DriverStatus(
          identity: IdentityState.verified,
          registration: DriverRegistration(),
        ),
      ),
      isNull,
    );
    expect(
      IdentityReview.registrationOf(
        'd1',
        const DriverStatus(registration: DriverRegistration(pending: true)),
      ),
      isNull,
    );
  });

  test('pestañas Conductores · Clientes y el contador (RF-17, RF-18)', () {
    final list = [
      IdentityReview.of('d1', photos())!,
      IdentityReview.of('c1', photos(role: AccountRole.client))!,
      IdentityReview.registrationOf('r1', registration)!,
      IdentityReview.of('c2', photos(role: AccountRole.client))!,
    ];
    ids(ReviewFilter f) => [
      for (final r in list)
        if (f.includes(r)) r.driverId,
    ];
    expect(list.map((r) => r.step), [
      ValidationStep.identity,
      ValidationStep.identity,
      ValidationStep.registration,
      ValidationStep.identity,
    ]);
    expect(ids(ReviewFilter.drivers), ['d1', 'r1']);
    expect(ids(ReviewFilter.clients), ['c1', 'c2']);
    expect(ReviewFilter.clients.count(list), 2);
    expect(ReviewFilter.clients.count(const []), 0);
  });

  test('registro que reutiliza una tarjeta aprobada: la muestra', () {
    const card = VehicleCard(
      type: 'moto',
      state: CardState.approved,
      submissionId: 't1',
    );
    final review = IdentityReview.registrationOf(
      'd1',
      const DriverStatus(
        identity: IdentityState.verified,
        registration: DriverRegistration(pending: true, cardType: 'moto'),
        cards: {'moto': card},
      ),
    )!;
    expect(review.card, card);
    expect(review.isRegistration, isTrue);
  });
}
