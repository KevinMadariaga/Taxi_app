import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/admin_activation/view_models/admin_activation_view_model.dart';
import 'package:taxi_app/ui/admin_driver/view_models/admin_driver_view_model.dart';
import 'package:taxi_app/ui/admin_home/view_models/admin_home_view_model.dart';
import 'package:taxi_app/ui/admin_memberships/view_models/admin_memberships_view_model.dart';
import 'package:taxi_app/ui/admin_users/view_models/admin_users_view_model.dart';
import 'package:taxi_app/ui/driver_activation/view_models/driver_activation_view_model.dart';
import 'package:taxi_app/utils/phone.dart';
import 'dart:io';

import '../../../testing/fakes/fake_admin_inbox_repository.dart';
import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../../testing/fakes/fake_membership_repository.dart';
import '../../../testing/fakes/fake_report_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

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

    setUp(() {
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
      users = FakeManagedUserRepository([
        fakeManagedDriver(requested: true),
        fakeManagedDriver(id: 'd2', expiresAt: inDays(2)),
        fakeManagedDriver(id: 'd3', expiresAt: inDays(2), isDisabled: true),
      ]);
      final vm = build();
      await pumpEventQueue();
      expect(vm.pending, [
        PendingKind.waitingTrips,
        PendingKind.activations,
        PendingKind.reports,
        PendingKind.expiring,
      ]);
      expect(vm.pendingCount, 5);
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
      fakeManagedDriver(id: 'd2', firstName: 'Luz', expiresAt: inDays(9)),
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
    List<String> ids(DriverStatus s) => [
      for (final d in vm.driversWith(s)) d.id,
    ];
    expect(ids(DriverStatus.pending), ['d1']);
    expect(ids(DriverStatus.active), ['d2']);
    expect(ids(DriverStatus.inactive), ['d3']);
    expect(vm.clients.map((c) => c.id), ['c2', 'c1']);
    expect(vm.unfinishedClients, 1);

    vm.search('noe');
    expect(ids(DriverStatus.active), isEmpty);
    expect(ids(DriverStatus.inactive), ['d3']);

    // Deshabilitar un cliente se ve sin volver a leer.
    vm.search('');
    await vm.setDisabled.execute((user: vm.clients.first, disabled: true));
    expect(vm.clients.first.isDisabled, isTrue);
    expect(repo.clientLoads, 1);
  });

  test('aprobar pide el valor: en blanco no, 0 sí', () async {
    final memberships = FakeMembershipRepository();
    final vm = AdminActivationViewModel(
      driver: fakeManagedDriver(requested: true),
      auth: auth,
      memberships: memberships,
      now: () => now,
    );
    addTearDown(vm.dispose);
    expect(vm.isRenewal, isFalse);
    expect(vm.canApprove, isFalse);
    vm.writeAmount('0');
    expect(vm.canApprove, isTrue);
    vm.writeAmount('30.000');
    vm.chooseCustom();
    vm.writeDays('');
    expect(vm.canApprove, isFalse);
    expect(vm.endsAt, isNull);
    vm.writeDays('400');
    expect(vm.canApprove, isFalse);
    vm.writeDays('10');
    expect(vm.endsAt, inDays(10));
    await vm.approve.execute();
    expect(memberships.activated.single, (
      driver: 'd1',
      days: 10,
      amount: 30000,
      admin: 'a1',
    ));
  });

  test('al renovar la fecha suma lo que le queda', () {
    final vm = AdminActivationViewModel(
      driver: fakeManagedDriver(expiresAt: inDays(5)),
      auth: auth,
      memberships: FakeMembershipRepository(),
      now: () => now,
    )..chooseDays(15);
    addTearDown(vm.dispose);
    expect(vm.isRenewal, isTrue);
    expect(vm.endsAt, inDays(20));
  });

  test('membresías: grupos, total del mes y recordatorio', () async {
    final memberships = FakeMembershipRepository()
      ..payments = const [
        MembershipPayment(
          id: 'p1',
          driverId: 'd1',
          driverName: 'Jairo',
          days: 30,
          amount: 30000,
        ),
        MembershipPayment(
          id: 'p2',
          driverId: 'd2',
          driverName: 'Luz',
          days: 7,
          amount: 0,
        ),
      ];
    final vm = AdminMembershipsViewModel(
      users: FakeManagedUserRepository([
        fakeManagedDriver(expiresAt: inDays(6)),
        fakeManagedDriver(id: 'd2', expiresAt: inDays(1)),
        fakeManagedDriver(id: 'd3', expiresAt: inDays(20)),
        fakeManagedDriver(id: 'd4', expiresAt: inDays(-8)),
        fakeManagedDriver(id: 'd5', expiresAt: inDays(-2)),
        fakeManagedDriver(id: 'd6'),
      ]),
      memberships: memberships,
      now: () => now,
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
    List<String> ids(MembershipGroup g) => [
      for (final d in vm.driversIn(g)) d.id,
    ];
    expect(ids(MembershipGroup.expiring), ['d2', 'd1']);
    expect(ids(MembershipGroup.active), ['d2', 'd1', 'd3']);
    expect(ids(MembershipGroup.expired), ['d5', 'd4']);
    expect(vm.monthTotal, 30000);
    expect(memberships.paymentsSince, DateTime.utc(2026, 12, 1, 5));
    await vm.remind.execute();
    expect(memberships.reminded.single, ['d2', 'd1']);
  });

  test('ficha: pausar, quitar la pausa y las demás acciones', () async {
    final users = FakeManagedUserRepository([fakeManagedDriver()]);
    final pauses = FakeDriverPauseRepository();
    final memberships = FakeMembershipRepository();
    final apps = FakeExternalAppsRepository();
    final vm = AdminDriverViewModel(
      driverId: 'd1',
      auth: auth,
      users: users,
      pauses: pauses,
      memberships: memberships,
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
    expect(memberships.revoked, ['d1']);
    expect(users.calls, ['quitar d1', 'deshabilitar d1 a1', 'habilitar d1 a1']);

    await vm.write();
    expect(apps.opened.single.phone, '573001234567');
    expect(whatsAppNumber('+57 300 123 4567'), '573001234567');
  });

  test('el conductor envía el comprobante y queda en revisión', () async {
    final users = FakeUserRepository();
    File? picked;
    final vm = DriverActivationViewModel(
      auth: FakeAuthRepository(currentUserId: 'd1'),
      users: users,
      externalApps: FakeExternalAppsRepository(),
      pickImage: (_) async => picked,
    );
    addTearDown(vm.dispose);
    await vm.sendReceipt.execute(ImageSource.gallery);
    expect(vm.isInReview, isFalse);
    expect(users.driverCalls, isEmpty);

    picked = File('pago.jpg');
    await vm.sendReceipt.execute(ImageSource.gallery);
    expect(vm.isInReview, isTrue);
    expect(users.driverCalls, ['comprobante']);
  });
}
