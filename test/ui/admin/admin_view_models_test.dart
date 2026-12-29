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
import 'package:taxi_app/domain/models/vehicle_card.dart';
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
      auth: auth,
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

    test('todas las solicitudes en el mapa; con otro filtro, solo las que '
        'nadie acepta', () async {
      trips.live = [
        trip('v1', SolicitudEstado.buscando, ago: 1),
        trip('v2', SolicitudEstado.buscando, ago: 4),
        trip('v3', SolicitudEstado.enRuta, driver: 'd1'),
      ];
      final vm = build();
      addTearDown(vm.dispose);
      await pumpEventQueue();
      List<String> shown() => [for (final r in vm.visibleRequests) r.trip.id];
      expect(shown(), ['v1', 'v2']);
      vm.setFilter(MapFilter.free);
      expect(shown(), ['v2']);
      vm.setFilter(MapFilter.requests);
      expect(shown(), ['v1', 'v2']);
      expect(vm.visibleTrips, isEmpty);
      expect(vm.requestOf('v1'), isNotNull);
      // La que ya aceptaron no se abre como solicitud.
      expect(vm.requestOf('v3'), isNull);
    });

    test('avisos: todas las solicitudes o solo las que nadie acepta', () async {
      final vm = build();
      addTearDown(vm.dispose);
      expect(vm.notifyAllRequests, isNull);
      await pumpEventQueue();
      expect(vm.notifyAllRequests, isTrue);
      await vm.setRequestAlerts.execute(false);
      expect(vm.notifyAllRequests, isFalse);
      expect(users.calls, ['avisos a1 false']);

      users.fail = true;
      await vm.setRequestAlerts.execute(true);
      expect(vm.setRequestAlerts.error, isTrue);
      expect(vm.notifyAllRequests, isFalse);
    });

    test('avisos: si no se pudieron leer, se reintenta', () async {
      users.failProfile = true;
      final vm = build();
      addTearDown(vm.dispose);
      await pumpEventQueue();
      expect(vm.notifyAllRequests, isNull);
      users.failProfile = false;
      await vm.loadAlerts();
      expect(vm.notifyAllRequests, isTrue);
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
      expect(vm.countOf(PendingKind.drivers), 0);
      expect(vm.pending, [PendingKind.waitingTrips]);

      identity.emitPending([review('d1'), review('d2')]);
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.drivers), 2);
      expect(vm.pending, [PendingKind.waitingTrips, PendingKind.drivers]);
      expect(vm.pendingCount, 3);

      vm.dispose();
      identity.emitPending([review('d3')]);
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.drivers), 2);
    });

    test('separa clientes de conductores, con sus tarjetas (RF-18)', () async {
      DriverStatus photos(AccountRole role) => DriverStatus(
        identity: IdentityState.inReview,
        accountRole: role,
        submission: const IdentitySubmission(id: 'e'),
      );
      final looseCard = DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        cards: const {
          'carro': VehicleCard(type: 'carro', state: CardState.inReview),
          'moto': VehicleCard(type: 'moto', state: CardState.inReview),
        },
      );
      final vm = build();
      await pumpEventQueue();
      expect(vm.reviewCount, 0);

      identity.emitPending([
        IdentityReview.of('d1', photos(AccountRole.driver))!,
        IdentityReview.of('c1', photos(AccountRole.client))!,
        ...IdentityReview.cardsOf('d2', looseCard),
      ]);
      await pumpEventQueue();
      expect(vm.countOf(PendingKind.drivers), 3);
      expect(vm.countOf(PendingKind.clients), 1);
      expect(vm.reviewCount, 4);
      vm.dispose();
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
    final vm = AdminUsersViewModel(
      users: repo,
      auth: auth,
      status: FakeDriverStatusRepository(),
      now: () => now,
    );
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

  test('usuarios: validados y qué le falta a cada uno', () async {
    const verified = DriverStatus(identity: IdentityState.verified);
    final status = FakeDriverStatusRepository()
      ..verified = {
        'd1': const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cardInUse: true,
        ),
        'd2': const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
        ),
        'd3': verified,
        'c1': verified,
      };
    final vm = AdminUsersViewModel(
      users: FakeManagedUserRepository([
        for (final id in ['d1', 'd2', 'd3', 'd4']) fakeManagedDriver(id: id),
        fakeManagedClient(),
        fakeManagedClient(id: 'c2'),
      ]),
      auth: auth,
      status: status,
      now: () => now,
    );
    addTearDown(vm.dispose);
    expect(vm.knowsValidation, isFalse);
    vm.openClients();
    await pumpEventQueue();
    expect(vm.knowsValidation, isTrue);
    expect(
      {for (final d in vm.drivers) d.id: vm.missingOf(d)},
      {
        'd1': null,
        'd2': ValidationStep.card,
        'd3': ValidationStep.registration,
        'd4': ValidationStep.identity,
      },
    );
    expect(vm.countOf(UserFilter.validated, drivers: true), 1);
    expect(vm.countOf(UserFilter.pending, drivers: true), 3);

    // Cada pestaña con su filtro; a un cliente le basta la identidad.
    vm.setFilter(UserFilter.validated, drivers: false);
    expect(vm.clients.map((c) => c.id), ['c1']);
    expect(vm.drivers, hasLength(4));
    vm.setFilter(UserFilter.pending, drivers: true);
    expect(vm.drivers, hasLength(3));

    // Al aprobarlo cambia solo.
    status.emitVerified({...status.verified, 'c2': verified});
    await pumpEventQueue();
    expect(vm.clients, hasLength(2));
  });

  test('ficha: los tres pasos y cuándo se aprobaron', () async {
    final identity = FakeIdentityRepository()
      ..decisions['d1'] = [
        // La tarjeta no cuenta como aprobación de las fotos.
        IdentityDecision(
          type: IdentityDecisionType.approved,
          at: inDays(-1),
          isIdentity: false,
        ),
        IdentityDecision(type: IdentityDecisionType.approved, at: inDays(-3)),
      ];
    final status = FakeDriverStatusRepository(
      status: DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        activatedAt: inDays(-2),
      ),
    );
    final vm = AdminDriverViewModel(
      driverId: 'd1',
      auth: auth,
      users: FakeManagedUserRepository([fakeManagedDriver()]),
      pauses: FakeDriverPauseRepository(),
      memberships: FakeMembershipRepository(),
      status: status,
      identity: identity,
      wallet: FakeWalletRepository(),
      trips: FakeTripRepository(),
      reports: FakeReportRepository(),
      externalApps: FakeExternalAppsRepository(),
      now: () => now,
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
    expect(vm.isValidated, isFalse);
    expect(vm.stepOf(ValidationStep.identity), (done: true, at: inDays(-3)));
    expect(vm.stepOf(ValidationStep.registration), (
      done: true,
      at: inDays(-2),
    ));
    expect(vm.stepOf(ValidationStep.card), (done: false, at: null));

    status.emit(
      DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        cardInUse: true,
        cards: {
          'carro': VehicleCard(
            type: 'carro',
            state: CardState.approved,
            decidedAt: inDays(-1),
          ),
        },
      ),
    );
    await pumpEventQueue();
    expect(vm.isValidated, isTrue);
    expect(vm.stepOf(ValidationStep.card).at, inDays(-1));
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
      identity: FakeIdentityRepository(),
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
          isActivated: true,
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
      identity: FakeIdentityRepository(),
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
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 2000,
        ),
      );
      await pumpEventQueue();
      expect(vm.canAccept, isTrue);
      status.emit(
        DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 9000,
          pausedUntil: now.add(const Duration(hours: 1)),
        ),
      );
      await pumpEventQueue();
      expect((vm.canReceive, vm.canAccept), (false, false));

      // Con la tarjeta exigida y sin ella tampoco recibe.
      status.emit(
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 9000,
        ),
      );
      await pumpEventQueue();
      expect(vm.canReceive, isTrue);
      status.emitProgram(const CommissionProgram(requiresCard: true));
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

    test('si el ajuste ya estaba aplicado, el resultado lo dice', () async {
      wallet.repeatedAdjustment = true;
      final vm = build()
        ..writeAdjustAmount('3000')
        ..writeAdjustReason('Bono');
      addTearDown(vm.dispose);
      await vm.adjust.execute();
      expect((vm.adjust.result! as Ok<bool>).value, isTrue);
    });

    test(
      'reintentar tras un error manda el mismo id; otro ajuste, no',
      () async {
        wallet.error = const AppException('El servidor tardó en responder.');
        final vm = build()
          ..writeAdjustAmount('3000')
          ..writeAdjustReason('Bono');
        addTearDown(vm.dispose);
        await vm.adjust.execute();
        await vm.adjust.execute();
        vm.writeAdjustAmount('4000');
        wallet.error = null;
        await vm.adjust.execute();
        vm
          ..writeAdjustAmount('4000')
          ..writeAdjustReason('Bono');
        await vm.adjust.execute();
        final ids = wallet.adjustmentIds;
        expect(ids, hasLength(4));
        expect(ids[1], ids[0]);
        expect({...ids}, hasLength(3));
      },
    );
  });

  group('ajustes: activar la comisión (RF-64)', () {
    test('muestra si ya rige y la activa una sola vez', () async {
      final status = FakeDriverStatusRepository();
      final vm = AdminSettingsViewModel(
        auth: auth,
        users: FakeManagedUserRepository(),
        status: status,
        identity: FakeIdentityRepository(),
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
        identity: FakeIdentityRepository(),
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
        identity: FakeIdentityRepository(),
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

  group('ajustes: las dos exigencias (004 RF-2, RF-38, RF-41)', () {
    late FakeDriverStatusRepository status;
    late FakeIdentityRepository identity;

    setUp(() {
      status = FakeDriverStatusRepository()..missingCards = 7;
      identity = FakeIdentityRepository();
    });

    AdminSettingsViewModel build() {
      final vm = AdminSettingsViewModel(
        auth: auth,
        users: FakeManagedUserRepository(),
        status: status,
        identity: identity,
      );
      addTearDown(vm.dispose);
      return vm;
    }

    test('lee las dos y cuántos conductores no tienen tarjeta', () async {
      final vm = build();
      expect(vm.clientRequirement, isNull);
      expect(vm.missingCards, isNull);
      await pumpEventQueue();
      expect(vm.clientRequirement, isFalse);
      expect(vm.program!.requiresCard, isFalse);
      expect(vm.missingCards, 7);
    });

    test('encienden y apagan por el servidor', () async {
      final vm = build();
      await pumpEventQueue();
      await vm.setCardRequirement.execute(true);
      await pumpEventQueue();
      expect(status.cardRequirementCalls, [true]);
      expect(vm.program!.requiresCard, isTrue);

      await vm.setClientRequirement.execute(true);
      await pumpEventQueue();
      expect(identity.calls, ['requirement:true']);
      expect(vm.clientRequirement, isTrue);
      await vm.setClientRequirement.execute(false);
      await pumpEventQueue();
      expect(vm.clientRequirement, isFalse);
    });

    test('sin red no cambian y queda el error', () async {
      status.error = const NoConnectionException();
      identity.error = const NoConnectionException();
      final vm = build();
      await pumpEventQueue();
      await vm.setCardRequirement.execute(true);
      await vm.setClientRequirement.execute(true);
      expect(vm.setCardRequirement.error, isTrue);
      expect(vm.setClientRequirement.error, isTrue);
      expect(vm.program!.requiresCard, isFalse);
      expect(vm.clientRequirement, isFalse);
    });

    test('"recibir ni aceptar" solo desde la entrada en vigor', () async {
      final vm = build();
      await pumpEventQueue();
      expect(vm.commissionStarted, isFalse);
      status.emitProgram(CommissionProgram(startsAt: DateTime(2026, 1, 1)));
      await pumpEventQueue();
      expect(vm.commissionStarted, isTrue);
    });
  });
}
