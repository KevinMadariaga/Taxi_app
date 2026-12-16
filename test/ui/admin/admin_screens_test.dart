import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/admin_activation/widgets/admin_activation_screen.dart';
import 'package:taxi_app/ui/admin_driver/widgets/admin_driver_screen.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_home_screen.dart';
import 'package:taxi_app/ui/admin_settings/widgets/admin_settings_screen.dart';

import '../../../testing/fakes/fake_admin_inbox_repository.dart';
import '../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../testing/fakes/fake_managed_user_repository.dart';
import '../../../testing/fakes/fake_membership_repository.dart';
import '../../../testing/fakes/fake_report_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';
import '../../test_helpers/pump_screen.dart';

void main() {
  late FakeManagedUserRepository users;
  late FakeMembershipRepository memberships;
  late FakeTripRepository trips;
  late FakeAdminInboxRepository inbox;
  late FakeDriverPauseRepository pauses;

  setUp(() {
    final now = DateTime.now();
    users = FakeManagedUserRepository([
      fakeManagedDriver(requested: true, firstName: 'María Fernanda'),
      fakeManagedDriver(
        id: 'd2',
        firstName: 'Luz',
        expiresAt: now.add(const Duration(days: 3)),
      ),
      fakeManagedDriver(id: 'd3', firstName: 'Noé'),
      fakeManagedClient(registeredAt: now),
    ]);
    memberships = FakeMembershipRepository()
      ..payments = [
        MembershipPayment(
          id: 'p1',
          driverId: 'd2',
          driverName: 'Luz Ortiz',
          days: 30,
          amount: 30000,
          paidAt: now,
        ),
      ];
    trips = FakeTripRepository()
      ..live = [
        LiveTrip(
          const Trip(
            id: 'v1',
            status: SolicitudEstado.buscando,
            client: TripParty(name: 'Ana', position: Coordinates(8.2, -73.3)),
            destinationAddress: 'Hospital Emiro Quintero Cañizares',
            fare: 7000,
          ),
          requestedAt: now.subtract(const Duration(minutes: 5)),
        ),
      ];
    inbox = FakeAdminInboxRepository()
      ..counts[InboxKind.messages] = 4
      ..counts[InboxKind.reports] = 1;
    pauses = FakeDriverPauseRepository();
  });

  Future<void> show(
    WidgetTester tester,
    Widget screen, {
    ({Size size, double scale, bool dark})? variant,
  }) => ScreenFakes().pump(
    tester,
    screen,
    providers: [
      Provider<ManagedUserRepository>.value(value: users),
      Provider<MembershipRepository>.value(value: memberships),
      Provider<TripRepository>.value(value: trips),
      Provider<AdminInboxRepository>.value(value: inbox),
      Provider<DriverPauseRepository>.value(value: pauses),
      Provider<DriverPresenceRepository>.value(
        value: FakeDriverPresenceRepository(),
      ),
      Provider<ReportRepository>.value(value: FakeReportRepository()),
      Provider<ExternalAppsRepository>.value(
        value: FakeExternalAppsRepository(),
      ),
    ],
    variant: variant ?? screenVariants[1],
  );

  /// Cerrar la pantalla apaga el temporizador de los viajes.
  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  for (final v in [
    ...screenVariants,
    (size: const Size(1200, 800), scale: 1.0, dark: false),
  ]) {
    final name =
        '${v.size.width.toInt()} ×${v.scale}${v.dark ? ' en oscuro' : ''}';

    testWidgets('el panel se acomoda a $name', (tester) async {
      await show(tester, const AdminHomeScreen(), variant: v);
      expect(find.text('Ahora en Ocaña'), findsOneWidget);
      expect(find.byType(GoogleMap), findsOneWidget);
      expect(tester.getSize(find.byType(GoogleMap)).height, greaterThan(400));
      expect(find.text('Nadie ha aceptado un viaje'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Usuarios'));
      await tester.pumpAndSettle();
      expect(find.text('María Fernanda Ortiz'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Clientes'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez'), findsOneWidget);
      await tapText(tester, 'Ana Pérez');
      expect(find.text('Deshabilitar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('Deshabilitar'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Membresías').first);
      await tester.pumpAndSettle();
      expect(find.text('Enviarle un recordatorio'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(r'$30.000'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Más'));
      await tester.pumpAndSettle();
      expect(find.text('Estadísticas'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('la ficha del conductor se acomoda a $name', (tester) async {
      await show(tester, const AdminDriverScreen(driverId: 'd2'), variant: v);
      expect(find.text('Luz Ortiz'), findsOneWidget);
      expect(find.text('Revocar'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Quitar como conductor'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapText(tester, 'Pausar');
      await tapText(tester, '24 horas');
      expect(pauses.pausedUntil, hasLength(1));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('aprobar se acomoda a $name', (tester) async {
      await show(
        tester,
        AdminActivationScreen(driver: fakeManagedDriver(requested: true)),
        variant: v,
      );
      await tester.scrollUntilVisible(
        find.text('¿Cuánto pagó?'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tapText(tester, '15');
      await tester.enterText(find.byType(TextField), '20000');
      await tester.pumpAndSettle();
      expect(find.textContaining('El pago queda guardado.'), findsOneWidget);
      await tapText(tester, 'Aprobar');
      expect(memberships.activated.single.days, 15);
      expect(memberships.activated.single.amount, 20000);
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  }

  testWidgets('un pendiente abre lo suyo', (tester) async {
    await show(tester, const AdminHomeScreen());
    await tapText(tester, 'Nadie ha aceptado un viaje');
    expect(find.textContaining('Hospital Emiro'), findsWidgets);
    expect(find.textContaining(r'Ofrece $7.000'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Ofrece'))).pop();
    await tester.pumpAndSettle();
    await tapText(tester, '1 conductor quiere activarse');
    expect(find.text('Revisar activación'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la ficha de alguien que ya no existe lo dice', (tester) async {
    await show(tester, const AdminDriverScreen(driverId: 'otro'));
    expect(find.text('No se pudo ver este conductor'), findsOneWidget);
  });

  testWidgets('cerrar sesión pide confirmar y sale al login', (tester) async {
    await show(tester, const AdminSettingsScreen());
    expect(find.text('Kevin'), findsOneWidget);
    await tapText(tester, 'Cerrar sesión');
    await tapText(tester, 'Cerrar sesión');
    expect(find.textContaining('ruta /login'), findsOneWidget);
  });
}
