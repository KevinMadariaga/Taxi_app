import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/admin_driver/widgets/admin_driver_screen.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_home_screen.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_map.dart';
import 'package:taxi_app/ui/admin_home/widgets/admin_more_view.dart';
import 'package:taxi_app/ui/admin_settings/widgets/admin_settings_screen.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/app_exception.dart';

import '../../../testing/fakes/fake_admin_inbox_repository.dart';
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
import '../../test_helpers/pump_screen.dart';

void main() {
  late FakeManagedUserRepository users;
  late FakeMembershipRepository memberships;
  late FakeTripRepository trips;
  late FakeAdminInboxRepository inbox;
  late FakeDriverPauseRepository pauses;
  late FakeIdentityRepository identity;
  late FakeWalletRepository wallet;
  late FakeDriverStatusRepository status;

  setUp(() {
    identity = FakeIdentityRepository();
    final now = DateTime.now();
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
          balanceAfter: 12500,
        ),
      ]
      ..recharges = [
        Recharge(
          reference: 'r1',
          driverId: 'd2',
          balance: 10000,
          amountToPay: 11200,
          status: RechargeStatus.approved,
          flags: const ['segunda_transaccion'],
          createdAt: now,
        ),
      ];
    status = FakeDriverStatusRepository(
      status: const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        balance: 12500,
        firstTripPending: false,
        pendingReview: true,
      ),
    );
    users = FakeManagedUserRepository([
      fakeManagedDriver(requested: true, firstName: 'María Fernanda'),
      fakeManagedDriver(id: 'd2', firstName: 'Luz'),
      fakeManagedDriver(id: 'd3', firstName: 'Noé'),
      fakeManagedClient(registeredAt: now),
    ]);
    memberships = FakeMembershipRepository()
      ..payments = {
        'd2': [
          MembershipPayment(id: 'p1', days: 30, amount: 30000, paidAt: now),
        ],
      };
    trips = FakeTripRepository()
      ..live = [
        LiveTrip(
          const Trip(
            id: 'v1',
            status: SolicitudEstado.buscando,
            client: TripParty(
              id: 'c1',
              name: 'Ana',
              position: Coordinates(8.2, -73.3),
            ),
            destinationAddress: 'Hospital Emiro Quintero Cañizares',
            fare: 7000,
          ),
          requestedAt: now.subtract(const Duration(minutes: 5)),
          offerCount: 2,
        ),
      ];
    inbox = FakeAdminInboxRepository()
      ..counts[InboxKind.messages] = 4
      ..counts[InboxKind.reports] = 1;
    pauses = FakeDriverPauseRepository();
    status.verified = {
      'd2': const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        cardInUse: true,
      ),
    };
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
      Provider<IdentityRepository>.value(value: identity),
      Provider<DriverStatusRepository>.value(value: status),
      Provider<WalletRepository>.value(value: wallet),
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

      await tester.tap(find.text('Por validar'));
      await tester.pumpAndSettle();
      expect(find.text('Nada por validar'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Usuarios'));
      await tester.pumpAndSettle();
      expect(find.text('María Fernanda Ortiz'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('Validado'), findsOneWidget);
      await tester.tap(find.text('Clientes'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Pérez'), findsOneWidget);
      await tapText(tester, 'Ana Pérez');
      expect(find.text('Deshabilitar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('Deshabilitar'))).pop();
      await tester.pumpAndSettle();

      // Sin pestaña de membresías (RF-3).
      expect(find.text('Membresías'), findsNothing);

      await tester.tap(find.text('Más'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Estadísticas'),
        200,
        scrollable: find.descendant(
          of: find.byType(AdminMoreView),
          matching: find.byType(Scrollable),
        ),
      );
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('una solicitud del mapa se acomoda a $name', (tester) async {
      await show(tester, const AdminHomeScreen(), variant: v);
      tester.widget<AdminMap>(find.byType(AdminMap)).onRequestTap('v1');
      await tester.pumpAndSettle();
      expect(find.text(r'$7.000'), findsOneWidget);
      expect(find.text('Busca hace 5 min · 2 ofertas'), findsOneWidget);
      expect(find.text('Cliente validado'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Ver ficha del cliente');
      expect(find.text('Deshabilitar'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });

    testWidgets('la configuración se acomoda a $name', (tester) async {
      await show(tester, const AdminSettingsScreen(), variant: v);
      await tester.scrollUntilVisible(
        find.text('Terminar membresías'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Terminar membresías');
      await tapText(tester, 'Continuar');
      expect(find.text('¿Terminarlas ahora?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Cancelar');
      await close(tester);
    });

    testWidgets('la ficha del conductor se acomoda a $name', (tester) async {
      await show(tester, const AdminDriverScreen(driverId: 'd2'), variant: v);
      expect(find.text('Luz Ortiz'), findsOneWidget);
      expect(find.text('Revocar'), findsNothing);
      expect(find.text(r'$12.500'), findsOneWidget);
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

    testWidgets('ajustar saldo se acomoda a $name', (tester) async {
      await show(tester, const AdminDriverScreen(driverId: 'd2'), variant: v);
      await tapText(tester, 'Ajustar saldo');
      expect(find.text('Ajustar saldo'), findsWidgets);
      await tester.enterText(find.byType(TextField).first, '3000');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // El teclado abierto oculta el botón: se sigue con "Listo".
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      expect(find.text('Aplicar ajuste'), findsNothing);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await close(tester);
    });
  }

  testWidgets('un pendiente abre lo suyo', (tester) async {
    await show(tester, const AdminHomeScreen());
    await tapText(tester, 'Nadie ha aceptado un viaje');
    expect(find.textContaining('Hospital Emiro'), findsWidgets);
    expect(find.textContaining(r'Ofrece $7.000'), findsOneWidget);
    Navigator.of(tester.element(find.textContaining('Ofrece'))).pop();
    await tester.pumpAndSettle();
    // Pedir ser conductor ya no pide activar una membresía.
    expect(find.textContaining('activarse'), findsNothing);
    await close(tester);
  });

  testWidgets('pagos por revisar: varios abren la lista y uno, la ficha', (
    tester,
  ) async {
    wallet.flagged = [
      Recharge(
        reference: 'r1',
        driverId: 'd2',
        balance: 10000,
        status: RechargeStatus.approved,
        flags: const ['revertida'],
        createdAt: DateTime.now(),
      ),
      Recharge(
        reference: 'r2',
        driverId: 'd3',
        balance: 20000,
        status: RechargeStatus.review,
        flags: const ['monto_distinto'],
        createdAt: DateTime.now(),
      ),
    ];
    status.pendingReview = ['d3'];
    await show(tester, const AdminHomeScreen());
    expect(find.text('1 cobro por revisar'), findsOneWidget);
    await tapText(tester, '2 pagos por revisar');
    expect(find.text('Pagos por revisar'), findsOneWidget);
    expect(find.text('Revertida'), findsOneWidget);
    await tapText(tester, 'Noé Ortiz');
    expect(find.text('Conductor'), findsWidgets);
    await close(tester);
  });

  IdentityReview review(String id) => IdentityReview(
    driverId: id,
    submission: IdentitySubmission(id: 'e$id'),
  );

  IdentityReview client(String id) => IdentityReview(
    driverId: id,
    submission: IdentitySubmission(id: 'e$id'),
    status: const DriverStatus(accountRole: AccountRole.client),
  );

  testWidgets('sin nadie por validar no sale el pendiente', (tester) async {
    await show(tester, const AdminHomeScreen());
    expect(find.text('Conductores por validar'), findsNothing);
    expect(find.text('Clientes por validar'), findsNothing);
    await close(tester);
  });

  testWidgets('cada pendiente abre "Por validar" en su pestaña (RF-18)', (
    tester,
  ) async {
    identity.pending = [review('d2'), client('c1'), client('c2')];
    await show(tester, const AdminHomeScreen());
    await tapText(tester, 'Clientes por validar');
    expect(find.text('Clientes 2'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsOneWidget);
    expect(find.text('Luz Ortiz'), findsNothing);

    await tester.tap(find.text('Inicio'));
    await tester.pumpAndSettle();
    await tapText(tester, 'Conductores por validar');
    expect(find.text('Luz Ortiz'), findsOneWidget);
    expect(find.text('Ana Pérez'), findsNothing);

    // Al aprobarla sale de la lista.
    identity.emitPending([client('c1')]);
    await tester.pumpAndSettle();
    expect(find.text('Luz Ortiz'), findsNothing);
    expect(find.text('Nada por validar'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la solicitud que ya aceptaron lo dice', (tester) async {
    await show(tester, const AdminHomeScreen());
    tester.widget<AdminMap>(find.byType(AdminMap)).onRequestTap('otra');
    await tester.pumpAndSettle();
    expect(find.text('Ya no busca conductor'), findsOneWidget);
    await close(tester);
  });

  testWidgets('"Más": apagar el aviso de cada solicitud', (tester) async {
    await show(tester, const AdminHomeScreen());
    await tapText(tester, 'Más');
    expect(find.text('Encendido'), findsOneWidget);
    await tapText(tester, 'Avisar todas las solicitudes');
    expect(find.text('Apagado'), findsOneWidget);
    expect(users.notifyAllRequests, isFalse);
    await close(tester);
  });

  testWidgets('ficha con carro y moto: cada uno con su tarjeta', (
    tester,
  ) async {
    users = FakeManagedUserRepository([
      const ManagedUser(
        isDriver: true,
        isRegistrationComplete: true,
        profile: AccountProfile(
          driver: DriverProfile(id: 'd2', vehicleType: 'carro'),
          firstName: 'Luz',
          vehicles: [
            Vehicle(type: 'carro', plate: 'CAR123', model: 'Spark'),
            Vehicle(type: 'moto', plate: 'MOT12A', model: 'NMAX'),
          ],
        ),
      ),
    ]);
    status.status = const DriverStatus(
      identity: IdentityState.verified,
      isActivated: true,
      cardInUse: true,
      cards: {'carro': VehicleCard(type: 'carro', state: CardState.approved)},
    );
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    expect(find.text('Tarjeta aprobada · en uso'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('MOT12A'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Falta su tarjeta'), findsOneWidget);
    await close(tester);
  });

  testWidgets('ficha validada: el sello y los tres pasos', (tester) async {
    status.status = DriverStatus(
      identity: IdentityState.verified,
      isActivated: true,
      activatedAt: DateTime(2026, 12, 24, 15),
      cardInUse: true,
    );
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    expect(find.text('Conductor validado'), findsOneWidget);
    expect(find.text('Aprobado el 24/12/2026'), findsOneWidget);
    expect(find.text('Falta'), findsNothing);
    status.emit(const DriverStatus());
    await tester.pumpAndSettle();
    expect(find.text('Conductor validado'), findsNothing);
    expect(find.text('Falta'), findsNWidgets(3));
    await close(tester);
  });

  testWidgets('quitar conductor sin red lo dice (RF-35)', (tester) async {
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    await tester.scrollUntilVisible(
      find.text('Quitar como conductor'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    users.fail = true;
    await tapText(tester, 'Quitar como conductor');
    await tapText(tester, 'Quitar');
    expect(
      find.text(
        'No se pudo quitar el conductor. Revisa tu conexión e intenta de '
        'nuevo.',
      ),
      findsOneWidget,
    );
    expect(find.text('Luz Ortiz'), findsWidgets);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('exigir tarjeta: confirma con cuántos faltan y se apaga '
      '(RF-38, RF-41)', (tester) async {
    status.missingCards = 3;
    await show(tester, const AdminSettingsScreen());
    await tester.scrollUntilVisible(
      find.text('Exigir tarjeta de propiedad'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining('3 conductores sin tarjeta aprobada'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Enciéndela al subir la versión mínima'),
      findsOneWidget,
    );
    await tapText(tester, 'Exigir tarjeta de propiedad');
    expect(find.text('¿Exigir la tarjeta de propiedad?'), findsOneWidget);
    // Fase previa: solo "aceptar".
    expect(
      find.text(
        'Los conductores sin la tarjeta aprobada del vehículo que usan no '
        'podrán aceptar solicitudes. Hoy faltan 3. Puedes apagarlo cuando '
        'quieras.',
      ),
      findsOneWidget,
    );
    await tapText(tester, 'Cancelar');
    expect(status.cardRequirementCalls, isEmpty);

    await tapText(tester, 'Exigir tarjeta de propiedad');
    await tapText(tester, 'Exigir');
    expect(status.cardRequirementCalls, [true]);
    expect(find.text('Encendida'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    await tapText(tester, 'Exigir tarjeta de propiedad');
    expect(find.text('¿Dejar de exigir la tarjeta?'), findsOneWidget);
    await tapText(tester, 'Dejar de exigir');
    expect(status.cardRequirementCalls, [true, false]);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('ficha: dice por qué no puede recibir', (tester) async {
    status
      ..status = const DriverStatus(identity: IdentityState.verified)
      ..program = const CommissionProgram(requiresCard: true);
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    final reason = find.text('No · registro sin aprobar, sin tarjeta aprobada');
    await tester.scrollUntilVisible(
      reason,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(reason, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('exigir tarjeta con la comisión activa: "recibir ni aceptar"', (
    tester,
  ) async {
    status.program = CommissionProgram(startsAt: DateTime(2026, 1, 1));
    await show(tester, const AdminSettingsScreen());
    await tester.scrollUntilVisible(
      find.text('Exigir tarjeta de propiedad'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Exigir tarjeta de propiedad');
    expect(
      find.textContaining('no podrán recibir ni aceptar solicitudes'),
      findsOneWidget,
    );
    await tapText(tester, 'Cancelar');
  });

  testWidgets('exigir validación a clientes: confirma y sin red lo dice '
      '(RF-2)', (tester) async {
    await show(tester, const AdminSettingsScreen());
    await tester.scrollUntilVisible(
      find.text('Exigir validación a clientes'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.textContaining(
        'Enciéndela unas 6 h después de subir la versión '
        'mínima.',
      ),
      findsOneWidget,
    );
    identity.error = const NoConnectionException();
    await tapText(tester, 'Exigir validación a clientes');
    expect(find.text('¿Exigir la validación a los clientes?'), findsOneWidget);
    await tapText(tester, 'Exigir');
    expect(
      find.text('No se pudo cambiar. Revisa tu conexión e intenta de nuevo.'),
      findsOneWidget,
    );
    expect(identity.clientRequirement, isFalse);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    identity.error = null;
    await tapText(tester, 'Exigir validación a clientes');
    await tapText(tester, 'Exigir');
    expect(identity.clientRequirement, isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapText(tester, 'Exigir validación a clientes');
    expect(find.text('¿Dejar de exigir la validación?'), findsOneWidget);
    await tapText(tester, 'Dejar de exigir');
    expect(identity.clientRequirement, isFalse);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('la ficha abre la identidad del conductor', (tester) async {
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    await tester.scrollUntilVisible(
      find.text('Identidad'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Identidad');
    expect(find.text('Revisar identidad'), findsOneWidget);
    await close(tester);
  });

  testWidgets('la ficha muestra saldo, movimientos y recargas con marcas, y '
      'los pagos de membresía', (tester) async {
    memberships.payments = {...memberships.payments};
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    expect(find.text(r'$12.500'), findsOneWidget);
    expect(find.text('Cobro por revisar'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Segundo pago'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    // El cobro de $0 que quedó para revisión (RF-13).
    expect(find.text('En revisión'), findsOneWidget);
    expect(find.text('Sí'), findsNWidgets(2));
    expect(find.text(r'Pagó $11.200 · ref. r1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Pagos de membresía'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining(r'$30.000'), findsOneWidget);
    await close(tester);
  });

  testWidgets('ajustar: sin motivo el botón no sirve; con motivo resta', (
    tester,
  ) async {
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    await tapText(tester, 'Ajustar saldo');
    Finder apply() => find.ancestor(
      of: find.text('Aplicar ajuste'),
      matching: find.byType(AppButton),
    );
    expect(tester.widget<AppButton>(apply()).onPressed, isNull);
    await tapText(tester, 'Restar');
    await tester.enterText(find.byType(TextField).first, '5000');
    await tester.pumpAndSettle();
    expect(tester.widget<AppButton>(apply()).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, 'Cobro repetido');
    await tester.pumpAndSettle();
    await tapText(tester, 'Resolver también el cobro por revisar');
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(tester.widget<AppButton>(apply()).onPressed, isNotNull);
    await tapText(tester, 'Aplicar ajuste');
    expect(wallet.adjustments.single, (
      driverId: 'd2',
      amount: -5000,
      reason: 'Cobro repetido',
      resolveReview: true,
    ));
    expect(find.text('Saldo ajustado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await close(tester);
  });

  testWidgets('ajustar: \$0 cierra la revisión sin cobrar', (tester) async {
    await show(tester, const AdminDriverScreen(driverId: 'd2'));
    await tapText(tester, 'Ajustar saldo');
    Finder apply() => find.ancestor(
      of: find.text('Aplicar ajuste'),
      matching: find.byType(AppButton),
    );
    await tester.enterText(find.byType(TextField).first, '0');
    await tester.enterText(find.byType(TextField).last, 'No se cobra');
    await tester.pumpAndSettle();
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(
      find.text(r'Con $0 se cierra la revisión sin cobrar.'),
      findsNothing,
    );
    expect(tester.widget<AppButton>(apply()).onPressed, isNull);
    await tapText(tester, 'Resolver también el cobro por revisar');
    expect(
      find.text(r'Con $0 se cierra la revisión sin cobrar.'),
      findsOneWidget,
    );
    expect(tester.widget<AppButton>(apply()).onPressed, isNotNull);
    await tapText(tester, 'Aplicar ajuste');
    expect(wallet.adjustments.single, (
      driverId: 'd2',
      amount: 0,
      reason: 'No se cobra',
      resolveReview: true,
    ));
    await tester.pump(const Duration(seconds: 5));
    await close(tester);
  });

  testWidgets('activar la comisión pide dos confirmaciones', (tester) async {
    await show(tester, const AdminSettingsScreen());
    await tapText(tester, 'Activar comisión');
    expect(find.textContaining('10 % de cada carrera'), findsOneWidget);
    // RF-64: los validados siguen recibiendo; sin fin de la membresía, también
    // la termina.
    expect(
      find.textContaining(
        'Los que ya validaron su identidad siguen recibiendo solicitudes',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Ninguno recibe'), findsNothing);
    expect(
      find.textContaining('también se terminan las membresías'),
      findsOneWidget,
    );
    await tapText(tester, 'Continuar');
    expect(find.text('¿Activarla ahora?'), findsOneWidget);
    // Cancelar en la segunda no activa nada.
    await tapText(tester, 'Cancelar');
    expect(status.activations, 0);

    await tapText(tester, 'Activar comisión');
    await tapText(tester, 'Continuar');
    await tapText(tester, 'Activar comisión');
    expect(status.activations, 1);
    expect(find.text('Comisión activada'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.textContaining('Activa desde el'), findsOneWidget);
    expect(find.text('Activar comisión'), findsNothing);
  });

  ButtonStyle? styleOf(WidgetTester tester, String label) => tester
      .widget<ElevatedButton>(
        find.ancestor(
          of: find.text(label).last,
          matching: find.byType(ElevatedButton),
        ),
      )
      .style;

  testWidgets('terminar membresías pide dos confirmaciones (RF-72)', (
    tester,
  ) async {
    await show(tester, const AdminSettingsScreen());
    expect(
      find.text(
        'Las versiones viejas dejan de aceptar sin identidad validada. '
        'No se deshace.',
      ),
      findsOneWidget,
    );

    // Cancelar en la primera no registra nada.
    await tapText(tester, 'Terminar membresías');
    expect(
      find.text(
        'Las versiones viejas de la app ya no podrán aceptar sin identidad '
        'validada. Hazlo después de subir la versión mínima.',
      ),
      findsOneWidget,
    );
    expect(styleOf(tester, 'Continuar'), isNull);
    await tapText(tester, 'Cancelar');
    expect(status.terminations, 0);

    // Cancelar en la segunda tampoco.
    await tapText(tester, 'Terminar membresías');
    await tapText(tester, 'Continuar');
    expect(find.text('¿Terminarlas ahora?'), findsOneWidget);
    expect(
      find.text(
        'No se puede deshacer. Comprueba que ya subiste la versión mínima y '
        'que pasaron unas horas desde entonces.',
      ),
      findsOneWidget,
    );
    expect(styleOf(tester, 'Terminar membresías'), dangerButtonStyle);
    await tapText(tester, 'Cancelar');
    expect(status.terminations, 0);

    await tapText(tester, 'Terminar membresías');
    await tapText(tester, 'Continuar');
    await tapText(tester, 'Terminar membresías');
    expect(status.terminations, 1);
    expect(
      find.text(
        'Desde ahora nadie acepta sin identidad validada, tampoco con '
        'versiones viejas.',
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Membresías terminadas'), findsOneWidget);
    expect(find.textContaining('Desde el '), findsOneWidget);
    expect(find.text('Terminar membresías'), findsNothing);

    // Ya no se ofrece terminarlas al activar la comisión.
    await tapText(tester, 'Activar comisión');
    expect(find.textContaining('10 % de cada carrera'), findsOneWidget);
    expect(
      find.textContaining('también se terminan las membresías'),
      findsNothing,
    );
    await tapText(tester, 'Cancelar');
  });

  testWidgets('con la comisión activa, terminaron con ella (RF-72)', (
    tester,
  ) async {
    status.program = CommissionProgram(startsAt: DateTime(2026, 12, 20, 9));
    await show(tester, const AdminSettingsScreen());
    expect(find.text('Membresías terminadas'), findsOneWidget);
    expect(find.text('Terminaron al activar la comisión'), findsOneWidget);
    expect(find.text('Terminar membresías'), findsNothing);
  });

  testWidgets('si el servidor no termina las membresías, dice por qué', (
    tester,
  ) async {
    status.error = const AppException('Solo un administrador.');
    await show(tester, const AdminSettingsScreen());
    await tapText(tester, 'Terminar membresías');
    await tapText(tester, 'Continuar');
    await tapText(tester, 'Terminar membresías');
    expect(find.text('No se terminaron'), findsOneWidget);
    expect(find.textContaining('Solo un administrador.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Terminar membresías'), findsOneWidget);
  });

  testWidgets('la ficha de alguien que ya no existe lo dice', (tester) async {
    await show(tester, const AdminDriverScreen(driverId: 'otro'));
    expect(find.text('No se pudo ver este conductor'), findsOneWidget);
  });

  testWidgets('cerrar sesión pide confirmar y sale al login', (tester) async {
    await show(tester, const AdminSettingsScreen());
    expect(find.text('Kevin'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cerrar sesión'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Cerrar sesión');
    await tapText(tester, 'Cerrar sesión');
    expect(find.textContaining('ruta /login'), findsOneWidget);
  });
}
