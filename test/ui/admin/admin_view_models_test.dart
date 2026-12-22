import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/admin_driver/view_models/admin_driver_view_model.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/admin_settings/view_models/admin_settings_view_model.dart';
import 'package:taxi_app/ui/admin_users/view_models/admin_users_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/phone.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_admin_inbox_repository.dart';
import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../testing/fakes/fake_identity_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../../testing/fakes/fake_membership_repository.dart';
import '../../../testing/fakes/fake_report_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';
import '../../../testing/fakes/fake_wallet_repository.dart';

void main() {
  final now = DateTime.utc(2026, 12, 16, 15);
  DateTime inDays(int days) => now.add(Duration(days: days));
  final auth = FakeAuthRepository(currentUserId: 'a1');

  LiveTrip trip(String id, String status, {String driver = '', int ago = 0}) =>
      LiveTrip(
        Trip(
          id: id,
          status: status,
          driver: TripParty(id: driver, position: const Coordinates(8, -73)),
          client: const TripParty(position: Coordinates(8, -73)),
        ),
        requestedAt: now.subtract(Duration(minutes: ago)),
      );

  ConnectedDriver connected(String id) => ConnectedDriver(
    id: id,
    position: const Coordinates(8, -73),
    isMoto: false,
    seenAt: now,
  );

  group('inicio', () {
    late FakeManagedUserRepository users;
    late FakeDriverPresenceRepository presence;
    late FakeTripRepository trips;
    late FakeAdminInboxRepository inbox;
    late FakeIdentityRepository identity;
    late FakeWalletRepository wallet;
    late FakeDriverStatusRepository status;

    setUp(() {
      identity = FakeIdentityRepository();
      wallet = FakeWalletRepository();
      status = FakeDriverStatusRepository();
      users = FakeManagedUserRepository();
      presence = FakeDriverPresenceRepository();
      trips = FakeTripRepository();
      inbox = FakeAdminInboxRepository();
    });

    AdminHomeViewModel build() => AdminHomeViewModel(
      users: users,
      presence: presence,
      trips: trips,
      inbox: inbox,
      identity: identity,
      wallet: wallet,
      status: status,
      now: () => now,
    );

    test('no dice que está al día hasta que llega todo', () async {
      final vm = build();
      expect(vm.isLoading, isTrue);
      await pumpEventQueue();
      expect(vm.isLoading, isFalse);
    });

    test('separa libres y en viaje sin contar a nadie dos veces', () async {
      trips.live = [
        trip('v1', SolicitudEstado.enRuta, driver: 'd1'),
        trip('v2', SolicitudEstado.buscando, ago: 1),
        trip('v3', SolicitudEstado.buscando, ago: 4),
        trip('v4', SolicitudEstado.buscando, ago: 9),
      ];
      final vm = build();
      await pumpEventQueue();
      presence.emit([connected('d1'), connected('d2')]);
      await pumpEventQueue();
      expect((vm.freeCount, vm.onTripCount), (1, 1));
      expect(vm.visibleDrivers.single.id, 'd2');
      // La que más espera, primero; la de un minuto aún no preocupa.
      expect(vm.waitingTrips.map((t) => t.trip.id), ['v4', 'v3']);

      vm.setFilter(MapFilter.free);
      expect(vm.visibleTrips, isEmpty);
      vm.setFilter(MapFilter.onTrip);
      expect(vm.visibleDrivers, isEmpty);
      expect(inbox.isAlerting, isTrue);
      vm.dispose();
      expect(inbox.isAlerting, isFalse);
    });

    test('los pendientes salen por urgencia y solo si hay', () async {
      trips.live = [trip('v1', SolicitudEstado.buscando, ago: 5)];
      inbox.counts[InboxKind.reports] = 2;
      // Pedir ser conductor ya no es un pendiente: lo es validar la identidad.
      users = FakeManagedUserRepository([fakeManagedDriver(requested: true)]);
      final vm = build();
      await pumpEventQueue();
      expect(vm.pending, [PendingKind.waitingTrips, PendingKind.reports]);
      expect(vm.pendingCount, 3);
      vm.dispose();
    });

    test('pagos y cobros por revisar, con el nombre del conductor', () async {
      users = FakeManagedUserRepository([
        fakeManagedDriver(),
        fakeManagedDriver(id: 'd2', firstName: 'Luz'),
      ]);
      Recharge recharge(String ref, String driver, int daysAgo) => Recharge(
        reference: ref,
        driverId: driver,
        balance: 10000,
        status: RechargeStatus.review,
        createdAt: inDays(-daysAgo),
      );
      wallet.flagged = [
        recharge('r1', 'd1', 1),
        recharge('r2', 'd2', 2),
        recharge('r3', 'd1', 3),
        // Muy vieja: ya no se cuenta como pendiente (sí sale en la ficha).
        recharge('r4', 'd2', 40),
      ];
      status.pendingReview = ['d2'];
      final vm = build();
      expect(vm.isLoading, isTrue);
      await pumpEventQueue();
      expect(vm.pending, [PendingKind.payments, PendingKind.charges]);
      expect(vm.countOf(PendingKind.payments), 3);
      expect(vm.countOf(PendingKind.charges), 1);
      expect(vm.paymentDrivers, ['d1', 'd2']);
      expect(vm.chargeDrivers, ['d2']);
      expect(vm.nameOf('d2'), 'Luz Ortiz');
      expect(vm.nameOf('otro'), 'Conductor');

      status.emitPendingReview(const []);
      await pumpEventQueue();
      expect(vm.pending, [PendingKind.payments]);
      vm.dispose();
    });

    test('cuenta los conductores por validar, después de los viajes', () async {
      IdentityReview review(String id) => IdentityReview(
        driverId: id,
        submission: IdentitySubmission(id: 'e$id'),
      );
      trips.live = [trip('v1', SolicitudEstado.buscando, ago: 5)];
      final vm = build();
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.identity), 0);
      expect(vm.pending, [PendingKind.waitingTrips]);

      identity.emitPending([review('d1'), review('d2')]);
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.identity), 2);
      expect(vm.pending, [PendingKind.waitingTrips, PendingKind.identity]);
      expect(vm.pendingCount, 3);

      vm.dispose();
      identity.emitPending([review('d3')]);
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.identity), 2);
    });

    test('si los viajes fallan conserva los últimos y lo dice', () async {
      trips.live = [trip('v1', SolicitudEstado.enRuta, driver: 'd1')];
      final vm = build();
      await pumpEventQueue();
      trips.fail = true;
      vm.isActive = false;
      vm.isActive = true;
      await pumpEventQueue();
      expect(vm.tripsFailed, isTrue);
      expect(vm.onTripCount, 1);
      vm.dispose();
    });
  });

  test('usuarios: agrupa, busca y solo cuenta los que no terminaron', () async {
    final repo = FakeManagedUserRepository([
      fakeManagedDriver(requested: true),
      fakeManagedDriver(id: 'd2', firstName: 'Luz'),
      fakeManagedDriver(id: 'd3', firstName: 'Noé'),
      fakeManagedClient(registeredAt: inDays(-30)),
      fakeManagedClient(id: 'c2', registeredAt: inDays(-1)),
      fakeManagedClient(id: 'c3', isRegistrationComplete: false),
    ]);
    final vm = AdminUsersViewModel(users: repo, auth: auth, now: () => now);
    addTearDown(vm.dispose);
    await pumpEventQueue();
    // Los clientes no se leen hasta abrir su pestaña, y solo una vez.
    expect(repo.clientLoads, 0);
    vm
      ..openClients()
      ..openClients();
    await pumpEventQueue();
    expect(repo.clientLoads, 1);
    // Una sola lista: sin grupos de membresía. El que pidió ser conductor
    // más reciente, primero.
    expect(vm.drivers.map((d) => d.id), ['d1', 'd2', 'd3']);
    expect(vm.clients.map((c) => c.id), ['c2', 'c1']);
    expect(vm.unfinishedClients, 1);

    vm.search('noe');
    expect(vm.drivers.map((d) => d.id), ['d3']);

    // Deshabilitar un cliente se ve sin volver a leer.
    vm.search('');
    await vm.setDisabled.execute((user: vm.clients.first, disabled: true));
    expect(vm.clients.first.isDisabled, isTrue);
    expect(repo.clientLoads, 1);
  });

  test('ficha: pausar, quitar la pausa y las demás acciones', () async {
    final users = FakeManagedUserRepository([fakeManagedDriver()]);
    final pauses = FakeDriverPauseRepository();
    final apps = FakeExternalAppsRepository();
    final vm = AdminDriverViewModel(
      driverId: 'd1',
      auth: auth,
      users: users,
      pauses: pauses,
      memberships: FakeMembershipRepository(),
      status: FakeDriverStatusRepository(),
      wallet: FakeWalletRepository(),
      trips: FakeTripRepository(),
      reports: FakeReportRepository()..about = 3,
      externalApps: apps,
      now: () => now,
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
    expect(vm.driver!.id, 'd1');
    expect(vm.reportCount, 3);
    expect(vm.pausedUntil, isNull);

    await vm.pauseFor.execute(const Duration(hours: 24));
    await vm.pauseFor.execute(Duration.zero);
    expect(pauses.pausedUntil, [inDays(1), now]);
    pauses.emit(DriverPause(until: inDays(1), byAdmin: true));
    await pumpEventQueue();
    expect(vm.pausedUntil, inDays(1));

    for (final action in DriverAction.values) {
      await vm.act.execute(action);
    }
    expect(users.calls, ['quitar d1', 'deshabilitar d1 a1', 'habilitar d1 a1']);

    await vm.write();
    expect(apps.opened.single.phone, '573001234567');
    expect(whatsAppNumber('+57 300 123 4567'), '573001234567');
  });

  group('ficha: saldo y comisión (RF-32, RF-33)', () {
    late FakeWalletRepository wallet;
    late FakeDriverStatusRepository status;
    late FakeMembershipRepository memberships;

    setUp(() {
      wallet = FakeWalletRepository()
        ..movements = [
          WalletMovement(
            id: 'revision_s2',
            type: WalletMovementType.commission,
            amount: 0,
            tripFare: 8000,
            underReview: true,
            createdAt: now,
          ),
          const WalletMovement(
            id: 'recarga_r1',
            type: WalletMovementType.recharge,
            amount: 10000,
            balanceAfter: 10000,
          ),
        ]
        ..recharges = const [
          Recharge(
            reference: 'r1',
            driverId: 'd1',
            balance: 10000,
            status: RechargeStatus.approved,
            flags: ['segunda_transaccion'],
          ),
        ];
      status = FakeDriverStatusRepository(
        status: const DriverStatus(
          identity: IdentityState.verified,
          balance: 1500,
          firstTripPending: false,
          pendingReview: true,
        ),
      );
      memberships = FakeMembershipRepository()
        ..payments = const {
          'd1': [MembershipPayment(id: 'p1', days: 30, amount: 30000)],
        };
    });

    AdminDriverViewModel build() => AdminDriverViewModel(
      driverId: 'd1',
      auth: auth,
      users: FakeManagedUserRepository([fakeManagedDriver()]),
      pauses: FakeDriverPauseRepository(),
      memberships: memberships,
      status: status,
      wallet: wallet,
      trips: FakeTripRepository(),
      reports: FakeReportRepository(),
      externalApps: FakeExternalAppsRepository(),
      now: () => now,
    );

    test('lo mismo que el servidor: saldo, movimientos, recargas, recibir y '
        'aceptar; los pagos de membresía se conservan', () async {
      final vm = build();
      addTearDown(vm.dispose);
      await pumpEventQueue();
      expect(vm.status.balance, 1500);
      expect(vm.movements.map((m) => m.id), ['revision_s2', 'recarga_r1']);
      expect(vm.recharges.single.flags, ['segunda_transaccion']);
      expect(vm.canReceive, isTrue);
      // Validado pero con menos de $2.000 y ya usó la primera.
      expect(vm.canAccept, isFalse);
      expect(vm.payments.single.amount, 30000);

      status.emit(
        const DriverStatus(identity: IdentityState.verified, balance: 2000),
      );
      await pumpEventQueue();
      expect(vm.canAccept, isTrue);
      status.emit(
        DriverStatus(
          identity: IdentityState.verified,
          balance: 9000,
          pausedUntil: now.add(const Duration(hours: 1)),
        ),
      );
      await pumpEventQueue();
      expect((vm.canReceive, vm.canAccept), (false, false));
    });

    test(
      'ajustar exige valor y motivo; restar manda el monto negativo',
      () async {
        final vm = build();
        addTearDown(vm.dispose);
        await pumpEventQueue();
        expect(vm.canApplyAdjust, isFalse);
        vm.writeAdjustAmount('5.000');
        expect(vm.canApplyAdjust, isFalse);
        vm.writeAdjustReason('   ');
        expect(vm.canApplyAdjust, isFalse);
        vm.writeAdjustReason('Cobro repetido');
        expect(vm.canApplyAdjust, isTrue);
        vm.writeAdjustAmount('0');
        expect(vm.canApplyAdjust, isFalse);
        vm
          ..writeAdjustAmount('5.000')
          ..chooseSubtract(true)
          ..chooseResolveReview(true);
        await vm.adjust.execute();
        expect(wallet.adjustments.single, (
          driverId: 'd1',
          amount: -5000,
          reason: 'Cobro repetido',
          resolveReview: true,
        ));
        expect(vm.adjust.completed, isTrue);
      },
    );

    test('\$0 solo sirve para resolver la revisión, con motivo', () async {
      final vm = build()
        ..writeAdjustAmount('0')
        ..writeAdjustReason('No se cobra');
      addTearDown(vm.dispose);
      await pumpEventQueue();
      expect(vm.canApplyAdjust, isFalse);
      vm.chooseResolveReview(true);
      expect(vm.canApplyAdjust, isTrue);
      vm.writeAdjustReason('  ');
      expect(vm.canApplyAdjust, isFalse);
      vm.writeAdjustReason('No se cobra');
      await vm.adjust.execute();
      expect(wallet.adjustments.single, (
        driverId: 'd1',
        amount: 0,
        reason: 'No se cobra',
        resolveReview: true,
      ));
    });

    test('si el servidor rechaza el ajuste queda el error', () async {
      wallet.error = const AppException('Solo un administrador.');
      final vm = build()
        ..writeAdjustAmount('3000')
        ..writeAdjustReason('Bono');
      addTearDown(vm.dispose);
      await vm.adjust.execute();
      expect(vm.adjust.result, isA<Error<void>>());
    });
  });

  group('ajustes: activar la comisión (RF-64)', () {
    test('muestra si ya rige y la activa una sola vez', () async {
      final status = FakeDriverStatusRepository();
      final vm = AdminSettingsViewModel(
        auth: auth,
        users: FakeManagedUserRepository(),
        status: status,
      );
      addTearDown(vm.dispose);
      expect(vm.program, isNull);
      await pumpEventQueue();
      expect(vm.profile.name, 'Kevin');
      expect(vm.program!.startsAt, isNull);
      expect(vm.canActivate, isTrue);

      await vm.activate.execute();
      await pumpEventQueue();
      expect(status.activations, 1);
      expect(vm.program!.startsAt, isNotNull);
      expect(vm.canActivate, isFalse);
    });

    test('si falla, queda el error y sigue sin activar', () async {
      final status = FakeDriverStatusRepository()
        ..error = const AppException('Solo un administrador.');
      final vm = AdminSettingsViewModel(
        auth: auth,
        users: FakeManagedUserRepository(),
        status: status,
      );
      addTearDown(vm.dispose);
      await pumpEventQueue();
      await vm.activate.execute();
      expect(vm.activate.result, isA<Error<void>>());
      expect(vm.canActivate, isTrue);
    });
  });

  group('ajustes: terminar membresías (RF-72)', () {
    AdminSettingsViewModel build(FakeDriverStatusRepository status) {
      final vm = AdminSettingsViewModel(
        auth: auth,
        users: FakeManagedUserRepository(),
        status: status,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    test('se puede terminar una sola vez y después ya no', () async {
      final status = FakeDriverStatusRepository();
      final vm = build(status);
      expect(vm.canTerminate, isFalse);
      await pumpEventQueue();
      expect(vm.canTerminate, isTrue);

      await vm.terminate.execute();
      await pumpEventQueue();
      expect(status.terminations, 1);
      expect(vm.program!.membershipEndedAt, isNotNull);
      expect(vm.canTerminate, isFalse);
    });

    test('con la comisión activa ya terminaron: no se ofrece', () async {
      final vm = build(
        FakeDriverStatusRepository(
          program: CommissionProgram(startsAt: DateTime(2026, 12, 20)),
        ),
      );
      await pumpEventQueue();
      expect(vm.canTerminate, isFalse);
    });

    test('si falla, queda el error y se puede intentar otra vez', () async {
      final status = FakeDriverStatusRepository()
        ..error = const AppException('Solo un administrador.');
      final vm = build(status);
      await pumpEventQueue();
      await vm.terminate.execute();
      expect(vm.terminate.result, isA<Error<void>>());
      expect(vm.canTerminate, isTrue);
    });
  });
}
