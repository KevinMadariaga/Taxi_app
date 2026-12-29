import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/recharge.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/driver_wallet/widgets/driver_movements_screen.dart';
import 'package:taxi_app/ui/driver_wallet/widgets/driver_wallet_screen.dart';
import 'package:taxi_app/ui/driver_wallet/widgets/wallet_movement_tile.dart';

import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../test_helpers/pump_screen.dart';

/// Palabras que Apple asocia a contenido digital (decisión del usuario).
final _forbidden = RegExp(
  r'cr[eé]dito|moneda|puntos|premium|desbloque|membres[ií]a',
  caseSensitive: false,
);

class _SilentStatus extends FakeDriverStatusRepository {
  final _never = StreamController<DriverStatus>();

  @override
  Stream<DriverStatus> watch(String uid) => _never.stream;
}

class _FailingStatus extends FakeDriverStatusRepository {
  bool fail = true;

  @override
  Stream<DriverStatus> watch(String uid) =>
      fail ? Stream.error(Exception('unavailable')) : super.watch(uid);
}

final _day = DateTime.utc(2026, 12, 20, 17);

final _movements = [
  WalletMovement(
    id: 'comision_s2',
    type: WalletMovementType.commission,
    amount: -600,
    balanceAfter: 9400,
    tripId: 's2',
    tripFare: 6000,
    percentage: 10,
    createdAt: _day,
  ),
  WalletMovement(
    id: 'revision_s3',
    type: WalletMovementType.commission,
    amount: 0,
    tripId: 's3',
    tripFare: 8000,
    createdAt: _day,
    underReview: true,
  ),
  WalletMovement(
    id: 'recarga_r1',
    type: WalletMovementType.recharge,
    amount: 10000,
    balanceAfter: 10000,
    createdAt: _day,
  ),
  WalletMovement(
    id: 'comision_s1',
    type: WalletMovementType.firstTrip,
    amount: 0,
    balanceAfter: 0,
    tripFare: 6000,
    createdAt: _day,
  ),
];

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  late FakeDriverStatusRepository status;
  late FakeWalletRepository wallet;
  late FakeExternalAppsRepository apps;

  setUp(() {
    fakes = ScreenFakes();
    status = FakeDriverStatusRepository(
      status: const DriverStatus(
        balance: 3000,
        firstTripPending: false,
        pendingReview: true,
      ),
    );
    wallet = FakeWalletRepository();
    apps = FakeExternalAppsRepository();
  });

  Future<void> pump(
    WidgetTester tester, {
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
    bool settle = true,
  }) => fakes.pump(
    tester,
    const DriverWalletScreen(),
    variant: variant,
    settle: settle,
    providers: [
      Provider<DriverStatusRepository>.value(value: status),
      Provider<WalletRepository>.value(value: wallet),
      Provider<ExternalAppsRepository>.value(value: apps),
    ],
  );

  const options = [
    'pagas \$3.000',
    'pagas \$6.100',
    'pagas \$11.200',
    'pagas \$16.400',
    'pagas \$21.600',
  ];

  Finder optionOf(String text) =>
      find.ancestor(of: find.text(text), matching: find.byType(InkWell));

  for (final v in screenVariants) {
    testWidgets('saldo, mínimo y los cinco abonos con lo que se paga $v', (
      tester,
    ) async {
      wallet.movements = _movements;
      await pump(tester, variant: v);
      expect(find.text('Mis comisiones'), findsOneWidget);
      expect(find.text('Saldo para comisiones de carreras'), findsOneWidget);
      expect(find.text('\$3.000'), findsOneWidget);
      expect(
        find.textContaining(
          'necesitas al menos \$2.000 de saldo, o la comisión de la carrera '
          'si es mayor',
        ),
        findsOneWidget,
      );
      expect(find.text('Alcanza para \$60.000 en carreras'), findsOneWidget);
      for (final option in options) {
        expect(find.text(option), findsOneWidget);
      }
      // Un solo desglose: el de la elegida al abrir (D-13).
      expect(find.text('Costo de transacción'), findsOneWidget);
      expect(find.text('\$1.200'), findsOneWidget);
      expect(find.text('\$11.200'), findsOneWidget);
      expect(
        find.text('Este abono solo paga la comisión de Ride y no se retira.'),
        findsOneWidget,
      );
      expect(find.text('Pagar \$11.200'), findsOneWidget);
      expect(find.textContaining('50.000'), findsNothing);
      expect(find.textContaining(_forbidden), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('en 390×844 los cinco abonos se ven sin desplazar (CA-44)', (
    tester,
  ) async {
    await pump(tester);
    for (final option in options) {
      final rect = tester.getRect(find.text(option));
      expect(rect.bottom, lessThanOrEqualTo(844), reason: option);
    }
  });

  testWidgets('cada abono mide al menos 44 de alto', (tester) async {
    await pump(tester);
    for (final option in options) {
      expect(tester.getSize(optionOf(option)).height, greaterThanOrEqualTo(44));
    }
  });

  testWidgets('el aviso de no retirable va antes del botón de pagar', (
    tester,
  ) async {
    await pump(tester);
    final note = tester.getTopLeft(
      find.text('Este abono solo paga la comisión de Ride y no se retira.'),
    );
    final button = tester.getTopLeft(find.text('Pagar \$11.200'));
    expect(note.dy, lessThan(button.dy));
  });

  testWidgets('elegir otra recarga cambia el desglose y el monto; pagar abre '
      'el navegador y el saldo sigue siendo el del servidor', (tester) async {
    await pump(tester);
    await tapText(tester, 'pagas \$6.100');
    expect(find.text('\$1.100'), findsOneWidget);
    expect(find.text('\$6.100'), findsOneWidget);
    expect(find.text('Pagar \$11.200'), findsNothing);
    await tapText(tester, 'Pagar \$6.100');
    expect(wallet.createdRecharges, [5000]);
    expect(apps.links.single.toString(), contains('checkout.wompi.co'));
    expect(find.text('\$3.000'), findsOneWidget);
  });

  testWidgets('con un pago en proceso lo avisa antes de otro', (tester) async {
    wallet.recharges = const [
      Recharge(reference: 'r1', balance: 10000, status: RechargeStatus.pending),
    ];
    await pump(tester);
    expect(find.text('Pago en proceso'), findsOneWidget);
    await tapText(tester, 'Pagar \$11.200');
    expect(find.text('Tienes un pago en proceso'), findsOneWidget);
    await tapText(tester, 'Esperar');
    expect(wallet.createdRecharges, isEmpty);

    // La X tampoco paga.
    await tapText(tester, 'Pagar \$11.200');
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('Tienes un pago en proceso'), findsNothing);
    expect(wallet.createdRecharges, isEmpty);

    await tapText(tester, 'Pagar \$11.200');
    await tapText(tester, 'Pagar otro');
    expect(wallet.createdRecharges, [10000]);
  });

  testWidgets('un pago rechazado lo explica y deja intentar de nuevo', (
    tester,
  ) async {
    wallet.recharges = const [
      Recharge(
        reference: 'r1',
        balance: 10000,
        status: RechargeStatus.rejected,
      ),
    ];
    await pump(tester);
    expect(find.text('El pago no se completó'), findsOneWidget);
    expect(find.textContaining('Tu saldo no cambió'), findsOneWidget);
    await tapText(tester, 'Pagar \$11.200');
    expect(wallet.createdRecharges, [10000]);

    // La X lo cierra también para la próxima vez; otro fallo sí avisa.
    await tester.ensureVisible(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.text('El pago no se completó'), findsNothing);
    await pump(tester);
    expect(find.text('El pago no se completó'), findsNothing);
    wallet.emitRecharges(const [
      Recharge(reference: 'r2', balance: 5000, status: RechargeStatus.expired),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('El pago no se completó'), findsOneWidget);
  });

  testWidgets('saldo bajo: dice cuánto falta', (tester) async {
    status = FakeDriverStatusRepository(
      status: const DriverStatus(balance: 1200, firstTripPending: false),
    );
    await pump(tester);
    expect(find.textContaining('Te faltan \$800'), findsOneWidget);
    expect(find.textContaining('Alcanza para'), findsNothing);
  });

  testWidgets('primera carrera pendiente: no pide saldo', (tester) async {
    status = FakeDriverStatusRepository(status: const DriverStatus());
    await pump(tester);
    expect(find.text('Tu primera carrera no paga comisión.'), findsOneWidget);
    expect(find.textContaining('Te faltan'), findsNothing);
  });

  for (final v in screenVariants) {
    testWidgets('solo los dos últimos; "Ver todos" abre el historial por día '
        'con filtros $v', (tester) async {
      wallet.movements = _movements;
      await pump(tester, variant: v);
      expect(find.byType(WalletMovementTile), findsNWidgets(2));
      expect(find.text('Carrera de \$6.000'), findsOneWidget);
      expect(find.text('-\$600'), findsOneWidget);
      expect(find.text('Saldo \$9.400'), findsOneWidget);
      expect(find.text('En revisión'), findsOneWidget);

      await tapText(tester, 'Ver todos');
      expect(find.byType(DriverMovementsScreen), findsOneWidget);
      expect(find.textContaining('20 dic'), findsOneWidget);
      expect(find.text('Ver más antiguos'), findsNothing);
      expect(find.text('Primera carrera de \$6.000'), findsOneWidget);
      expect(find.textContaining(_forbidden), findsNothing);

      await tapText(tester, 'Abonos');
      expect(find.byType(WalletMovementTile), findsOneWidget);
      expect(find.text('+\$10.000'), findsOneWidget);
      await tapText(tester, 'Carreras');
      expect(find.byType(WalletMovementTile), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('al tocar una carrera sale su detalle y la X lo cierra $v', (
      tester,
    ) async {
      wallet.movements = _movements;
      await pump(tester, variant: v);
      await tapText(tester, 'Carrera de \$6.000');
      expect(find.text('Comisión de carrera'), findsOneWidget);
      expect(find.text('20 dic, 12:00 p. m.'), findsWidgets);
      // El porcentaje con que se cobró, no el de ahora.
      expect(find.text('10 %'), findsOneWidget);
      expect(find.text('Saldo antes'), findsOneWidget);
      expect(find.text('\$10.000'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.text('Comisión de carrera'), findsNothing);
    });
  }

  testWidgets('detalle de un abono: lo que pagó y el costo', (tester) async {
    wallet.movements = [
      WalletMovement(
        id: 'recarga_r1',
        type: WalletMovementType.recharge,
        amount: 10000,
        balanceAfter: 10000,
        reference: 'r1',
        createdAt: _day,
      ),
    ];
    wallet.recharges = const [
      Recharge(
        reference: 'r1',
        balance: 10000,
        amountToPay: 11300,
        status: RechargeStatus.approved,
      ),
    ];
    await pump(tester);
    await tapText(tester, 'Abono');
    expect(find.text('Pagaste con Wompi'), findsOneWidget);
    expect(find.text('\$11.300'), findsOneWidget);
    expect(find.text('\$1.300'), findsOneWidget);
  });

  testWidgets('cobro en revisión: sin saldos ni porcentaje, y al resolverse '
      'ya no dice que se revisa', (tester) async {
    wallet.movements = _movements;
    await pump(tester);
    await tapText(tester, 'Carrera de \$8.000');
    expect(find.textContaining('Estamos revisando'), findsOneWidget);
    expect(find.text('Saldo antes'), findsNothing);
    expect(find.text('Comisión de Ride'), findsNothing);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();

    status.emit(const DriverStatus(balance: 3000, firstTripPending: false));
    await tester.pumpAndSettle();
    expect(find.text('En revisión'), findsNothing);
    await tapText(tester, 'Carrera de \$8.000');
    expect(find.textContaining('Ya revisamos'), findsOneWidget);
    expect(find.textContaining('Aún no se descuenta'), findsNothing);
  });

  testWidgets('sin movimientos lo dice', (tester) async {
    await pump(tester);
    expect(find.text('Aún no tienes movimientos.'), findsOneWidget);
  });

  testWidgets('cargando muestra la espera', (tester) async {
    status = _SilentStatus();
    await pump(tester, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Pagar \$11.200'), findsNothing);
  });

  testWidgets('si no carga el saldo avisa y deja reintentar', (tester) async {
    final failing = _FailingStatus();
    status = failing;
    await pump(tester);
    expect(find.text('No pudimos cargar tus comisiones'), findsOneWidget);
    failing.fail = false;
    await tapText(tester, 'Reintentar');
    expect(find.text('\$0'), findsOneWidget);
  });

  testWidgets('sin tarifa en el servidor lo explica', (tester) async {
    wallet.quotes = const [];
    await pump(tester);
    expect(
      find.text(
        'Los abonos no están disponibles en este momento. Intenta más tarde.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Pagar'), findsNothing);
  });
}
