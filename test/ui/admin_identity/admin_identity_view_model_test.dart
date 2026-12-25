import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/admin_identity/view_models/admin_identity_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_identity_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import 'admin_vehicle_review_test.dart' show card, loose, registration;

/// La lista de revisiones no se pudo leer.
class FailingIdentityRepository extends FakeIdentityRepository {
  bool fail = true;

  @override
  Stream<List<IdentityReview>> watchPending() => fail
      ? Stream.error(const AppException('sin permiso'))
      : super.watchPending();
}

IdentityReview fakeReview({
  String driverId = 'd1',
  DateTime? at,
  String? previous,
  int attemptsUsed = 0,
  String? reference,
}) => IdentityReview.of(
  driverId,
  inReview(
    at: at,
    previous: previous,
    attemptsUsed: attemptsUsed,
    reference: reference,
  ),
)!;

/// `conductores_estado/{uid}` con el envío [submissionId] en revisión.
DriverStatus inReview({
  String submissionId = 'e1',
  DateTime? at,
  String? previous,
  int attemptsUsed = 0,
  String? reference,
  AccountRole role = AccountRole.driver,
  DriverRegistration? registration,
  Map<String, VehicleCard> cards = const {},
}) => DriverStatus(
  identity: IdentityState.inReview,
  attemptsUsed: attemptsUsed,
  approvedPhotoUrl: previous,
  accountRole: role,
  registration: registration,
  cards: cards,
  submission: IdentitySubmission(
    id: submissionId,
    submittedAt: at,
    capturePaths: const ['c/1.jpg', 'c/2.jpg', 'c/3.jpg'],
    proposedPhotoUrl: 'https://foto/nueva',
    referencePath: reference,
  ),
);

/// Ya validado, con su registro por decidir.
final registrationPending = DriverStatus(
  identity: IdentityState.verified,
  registration: const DriverRegistration(pending: true, cardType: 'carro'),
  cards: {'carro': card(withRegistration: true)},
);

void main() {
  setUpAll(setupFirebaseForTests);
  final now = DateTime.utc(2026, 12, 21, 15);

  group('lista', () {
    test('en el orden del servidor, con cuántas hay', () async {
      final identity = FakeIdentityRepository()
        ..pending = [
          fakeReview(at: now.subtract(const Duration(hours: 3))),
          fakeReview(driverId: 'd2', at: now),
        ];
      final users = FakeManagedUserRepository([
        fakeManagedDriver(),
        fakeManagedDriver(id: 'd2', firstName: 'Luz'),
      ]);
      final vm = AdminIdentityListViewModel(identity: identity, users: users);
      expect(vm.isLoading, isTrue);
      await pumpEventQueue();
      expect(vm.isLoading, isFalse);
      expect(vm.reviewsOf(ReviewFilter.drivers).map((r) => r.driverId), [
        'd1',
        'd2',
      ]);
      expect(vm.driverOf('d2')!.name, 'Luz Ortiz');
      vm.dispose();
    });

    test('pestañas, pasos y nombre de los clientes (RF-15, RF-17)', () async {
      final identity = FakeIdentityRepository()
        ..pending = [
          fakeReview(),
          IdentityReview.of('c1', inReview(role: AccountRole.client))!,
          IdentityReview.registrationOf('r1', registration())!,
          ...IdentityReview.cardsOf('t1', loose()),
        ];
      final vm = AdminIdentityListViewModel(
        identity: identity,
        users: FakeManagedUserRepository([
          fakeManagedDriver(),
          fakeManagedClient(),
        ]),
      );
      await pumpEventQueue();
      expect(vm.nameOf('c1'), 'Ana Pérez');
      List<String> drivers() => [
        for (final r in vm.reviewsOf(ReviewFilter.drivers)) r.driverId,
      ];
      expect(vm.reviewsOf(ReviewFilter.clients).map((r) => r.driverId), ['c1']);
      expect(drivers(), ['d1', 'r1', 't1']);
      vm.setStep(ValidationStep.registration);
      expect(drivers(), ['r1']);
      vm.setStep(ValidationStep.card);
      expect(drivers(), ['t1']);
      expect(vm.vehicleText(vm.reviewsOf(ReviewFilter.drivers).single), 'Moto');
      // El paso es de los conductores: ni la otra pestaña ni las cifras.
      expect(vm.reviewsOf(ReviewFilter.clients), hasLength(1));
      expect(vm.countOf(ReviewFilter.drivers), 3);
      vm.dispose();
    });

    test('cambia de pestaña si cambia el rol de la cuenta', () async {
      final identity = FakeIdentityRepository()
        ..pending = [IdentityReview.of('c1', inReview())!];
      final vm = AdminIdentityListViewModel(
        identity: identity,
        users: FakeManagedUserRepository(),
      );
      await pumpEventQueue();
      expect(vm.reviewsOf(ReviewFilter.drivers), hasLength(1));
      identity.emitPending([
        IdentityReview.of('c1', inReview(role: AccountRole.client))!,
      ]);
      await pumpEventQueue();
      expect(vm.reviewsOf(ReviewFilter.drivers), isEmpty);
      expect(vm.reviewsOf(ReviewFilter.clients), hasLength(1));
      vm.dispose();
    });

    test('si no se pudo leer lo dice y deja reintentar', () async {
      final identity = FailingIdentityRepository();
      final vm = AdminIdentityListViewModel(
        identity: identity,
        users: FakeManagedUserRepository(),
      );
      await pumpEventQueue();
      expect(vm.failed, isTrue);
      identity
        ..fail = false
        ..pending = [fakeReview()];
      vm.retry();
      await pumpEventQueue();
      expect(vm.failed, isFalse);
      expect(vm.reviewsOf(ReviewFilter.drivers), hasLength(1));
      vm.dispose();
    });
  });

  group('revisión', () {
    late FakeIdentityRepository identity;
    late FakeDriverStatusRepository statuses;

    setUp(() {
      identity = FakeIdentityRepository()
        ..decisions['d1'] = [
          IdentityDecision(
            type: IdentityDecisionType.rejectedPhotos,
            reason: 'La cara no se ve',
            at: now,
          ),
        ];
      statuses = FakeDriverStatusRepository(
        status: inReview(previous: 'https://foto/vieja', attemptsUsed: 1),
      );
    });

    /// [requested]: `solicitudConductor` en el perfil ("Ser conductor").
    AdminIdentityReviewViewModel build({bool requested = false}) =>
        AdminIdentityReviewViewModel(
          driverId: 'd1',
          identity: identity,
          users: FakeManagedUserRepository([
            fakeManagedDriver(requested: requested),
          ]),
          statuses: statuses,
        );

    test('junta fotos, datos, intentos y motivos anteriores', () async {
      final vm = build();
      await pumpEventQueue();
      expect(vm.isLoading, isFalse);
      expect(vm.driver!.vehicleText, 'ABC-123 · Spark Rojo');
      expect(vm.review!.status.approvedPhotoUrl, 'https://foto/vieja');
      expect(vm.review!.status.attemptsLeft, 2);
      expect(vm.decisions.single.reason, 'La cara no se ve');
      expect(vm.photos.result, isNotNull);
      expect(vm.captureUrls, hasLength(3));
      vm.dispose();
    });

    test(
      'la foto propuesta es la copia del servidor (referencia.jpg)',
      () async {
        statuses.status = inReview(reference: 'c/referencia.jpg');
        final vm = build();
        await pumpEventQueue();
        expect(vm.proposedPhotoUrl, 'https://files/c/referencia.jpg');
        vm.dispose();
      },
    );

    test('sin referencia, la foto del perfil al enviar', () async {
      final vm = build();
      await pumpEventQueue();
      expect(vm.proposedPhotoUrl, 'https://foto/nueva');
      vm.dispose();
    });

    test('si no cargan los enlaces, queda la foto del perfil', () async {
      statuses.status = inReview(reference: 'c/referencia.jpg');
      final vm = build();
      identity.error = const AppException('sin red');
      await pumpEventQueue();
      expect(vm.photos.error, isTrue);
      expect(vm.proposedPhotoUrl, 'https://foto/nueva');
      vm.dispose();
    });

    test('rechazar exige el tipo y el motivo', () async {
      final vm = build();
      await pumpEventQueue();
      expect(vm.canReject, isFalse);
      vm.writeReason('La placa no es la del carro');
      expect(vm.canReject, isFalse);
      vm.chooseByPhotos(false);
      vm.writeReason('   ');
      expect(vm.canReject, isFalse);
      vm.writeReason('La placa no es la del carro');
      expect(vm.canReject, isTrue);
      await vm.reject.execute();
      expect(identity.calls.last, 'reject:d1:e1:datos');
      expect(vm.outcome!.ok, isTrue);
      vm.dispose();
    });

    test('el último intento por fotos lo bloquea y se avisa', () async {
      statuses.status = inReview(attemptsUsed: 2);
      final vm = build();
      await pumpEventQueue();
      vm.chooseByPhotos(true);
      expect(vm.blocksDriver, isTrue);
      vm.chooseByPhotos(false);
      expect(vm.blocksDriver, isFalse);
      vm.dispose();
    });

    test('aprobar decide el envío que se vio y cierra', () async {
      final vm = build();
      await pumpEventQueue();
      await vm.approve.execute();
      expect(identity.calls.last, 'approve:d1:e1');
      expect(vm.outcome!.ok, isTrue);
      // Ya decidido: que deje de estar en revisión no es "otro lo resolvió".
      statuses.emit(const DriverStatus(identity: IdentityState.verified));
      await pumpEventQueue();
      expect(vm.outcome!.ok, isTrue);
      vm.dispose();
    });

    group('mensajes al aprobar (RF-25)', () {
      Future<String> approveWith(
        IdentityApproval approval, {
        DriverStatus? status,
        bool requested = false,
      }) async {
        if (status != null) statuses.status = status;
        identity.approval = approval;
        final vm = build(requested: requested);
        await pumpEventQueue();
        await vm.approve.execute();
        final message = vm.outcome!.message;
        vm.dispose();
        return message;
      }

      test('cliente', () async {
        expect(
          await approveWith(
            const IdentityApproval(
              identity: IdentityState.verified,
              role: AccountRole.client,
              activated: false,
            ),
            status: inReview(role: AccountRole.client),
          ),
          'Ya puede pedir viajes.',
        );
      });

      test('conductor sin registro', () async {
        expect(
          await approveWith(
            const IdentityApproval(
              identity: IdentityState.verified,
              role: AccountRole.driver,
              activated: false,
            ),
          ),
          'Identidad validada. Aún no ha enviado su registro de conductor.',
        );
      });

      test('rol cambiado mientras se revisaba', () async {
        expect(
          await approveWith(
            const IdentityApproval(
              identity: IdentityState.verified,
              role: AccountRole.client,
              activated: false,
            ),
          ),
          'Cambió a Cliente mientras revisabas. Se avisó como Cliente. '
          'Ya puede pedir viajes.',
        );
      });
    });

    // RF-16, RF-32, CA-17: sin identidad validada al enviar "Ser conductor"
    // el servidor no lo deja pendiente hasta que se aprueban las fotos.
    group('registro enviado antes de validar (pendiente: false)', () {
      DriverStatus sent({
        AccountRole role = AccountRole.driver,
        bool activated = false,
        String? cardType = 'carro',
      }) => DriverStatus(
        identity: IdentityState.inReview,
        accountRole: role,
        isActivated: activated,
        registration: DriverRegistration(cardType: cardType),
        cards: {if (cardType != null) 'carro': card(withRegistration: true)},
        submission: inReview().submission,
      );

      for (final role in AccountRole.values) {
        test('${role.name}: aprueba la identidad y, al llegar el registro '
            'pendiente, sigue con él (respuesta 34)', () async {
          statuses.status = sent(role: role);
          identity.approval = IdentityApproval(
            identity: IdentityState.verified,
            role: role,
            activated: false,
            registrationPending: true,
          );
          final vm = build(requested: true);
          await pumpEventQueue();
          expect(vm.showsRegistration, isTrue);
          final approving = vm.approve.execute();
          await pumpEventQueue();
          // El cambio en vivo aún no llega: abrirlo ya lo daría por resuelto.
          expect(vm.outcome, isNull);
          statuses.emit(registrationPending);
          await approving;
          expect(identity.calls.last, 'approve:d1:e1');
          expect(vm.outcome!.ok, isTrue);
          expect(
            vm.outcome!.message,
            'Falta decidir su registro de conductor.',
          );
          expect(vm.opensRegistration, isTrue);
          vm.dispose();
        });
      }

      Future<void> hidden(DriverStatus status, {bool requested = true}) async {
        statuses.status = status;
        final vm = build(requested: requested);
        await pumpEventQueue();
        expect(vm.showsRegistration, isFalse);
        await vm.approve.execute();
        expect(identity.calls.last, 'approve:d1:e1');
        vm.dispose();
      }

      test('en modo cliente, un registro viejo sin tarjeta no', () async {
        await hidden(sent(role: AccountRole.client, cardType: null));
      });

      test('ya activado no lo muestra', () async {
        await hidden(sent(activated: true));
      });

      test('rechazado (solicitudConductor en false) no lo muestra', () async {
        await hidden(sent(), requested: false);
      });
    });

    test('sin registro en revisión no muestra vehículo ni tarjeta', () async {
      statuses.status = inReview(role: AccountRole.client);
      final vm = build();
      await pumpEventQueue();
      expect(vm.showsRegistration, isFalse);
      await vm.approve.execute();
      expect(identity.calls.last, 'approve:d1:e1');
      vm.dispose();
    });

    test(
      'si otro administrador ya lo resolvió, cierra con el mensaje',
      () async {
        final vm = build();
        await pumpEventQueue();
        identity.error = const AppException(
          'Otro administrador ya resolvió esta revisión.',
        );
        await vm.approve.execute();
        expect(vm.outcome!.ok, isFalse);
        expect(
          vm.outcome!.message,
          'Otro administrador ya resolvió esta revisión.',
        );
        vm.dispose();
      },
    );

    test('sin conexión no cierra: deja reintentar', () async {
      final vm = build();
      await pumpEventQueue();
      identity.error = const NoConnectionException();
      await vm.approve.execute();
      expect(vm.outcome, isNull);
      expect(vm.approve.error, isTrue);
      vm.dispose();
    });

    test(
      'si deja de estar en revisión mientras se mira, ya se resolvió',
      () async {
        final vm = build();
        await pumpEventQueue();
        statuses.emit(const DriverStatus(identity: IdentityState.rejected));
        await pumpEventQueue();
        expect(vm.outcome!.ok, isFalse);
        expect(vm.outcome!.title, 'Ya no está pendiente');
        vm.dispose();
      },
    );

    test(
      'si envía otras fotos mientras se mira, ya no está pendiente',
      () async {
        final vm = build();
        await pumpEventQueue();
        statuses.emit(inReview(submissionId: 'e2'));
        await pumpEventQueue();
        expect(vm.outcome!.title, 'Ya no está pendiente');
        vm.dispose();
      },
    );

    test('mismo envío con otro dato no cierra la revisión', () async {
      final vm = build();
      await pumpEventQueue();
      statuses.emit(inReview(attemptsUsed: 1, previous: 'https://foto/vieja'));
      await pumpEventQueue();
      expect(vm.outcome, isNull);
      expect(vm.review, isNotNull);
      vm.dispose();
    });

    test('los Commands avisan al ViewModel', () async {
      final vm = build();
      await pumpEventQueue();
      var notified = 0;
      vm.addListener(() => notified++);
      identity.error = const NoConnectionException();
      await vm.photos.execute();
      expect(notified, greaterThan(0));
      vm.dispose();
    });

    test('bloqueado: se puede desbloquear, sin aprobar', () async {
      statuses.status = const DriverStatus(
        identity: IdentityState.blocked,
        attemptsUsed: 3,
      );
      final vm = build();
      await pumpEventQueue();
      expect(vm.review, isNull);
      expect(vm.outcome, isNull);
      expect(vm.isBlocked, isTrue);
      await vm.unlock.execute();
      expect(identity.calls, ['unlock:d1']);
      expect(vm.outcome!.ok, isTrue);
      vm.dispose();
    });
  });
}
