import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/trip_summary/widgets/trip_summary_header.dart';
import 'package:taxi_app/ui/trip_summary/widgets/trip_summary_screen.dart';

import '../../../../testing/fakes/fake_app_feedback_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';
import '../../../test_helpers/pump_screen.dart';

final _trip = Trip(
  id: 'v1',
  status: 'completado',
  client: const TripParty(name: 'Ana Torres', address: 'Calle 11 # 12-40'),
  driver: const TripParty(name: 'Juan Rodríguez', plate: 'ABC123'),
  destinationAddress: 'Parque principal de Ocaña',
  fare: 11000,
  fareAdjustment: 1000,
  paymentMethod: 'Efectivo',
  finishedAt: DateTime(2026, 12, 15, 15, 30),
);

void main() {
  late FakeTripRepository trips;
  late FakeAppFeedbackRepository feedback;
  late FakeWalletRepository wallet;

  setUp(() {
    trips = FakeTripRepository();
    feedback = FakeAppFeedbackRepository();
    wallet = FakeWalletRepository();
  });

  Future<void> pump(
    WidgetTester tester, {
    bool asDriver = false,
    bool fromHome = false,
    bool load = true,
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  }) async {
    tester.view.physicalSize = variant.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final screen = TripSummaryScreen(tripId: 'v1', asDriver: asDriver);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TripRepository>.value(value: trips),
          Provider<AppFeedbackRepository>.value(value: feedback),
          Provider<WalletRepository>.value(value: wallet),
          Provider<TripAlertsRepository>.value(
            value: FakeTripAlertsRepository(),
          ),
          Provider<AuthRepository>.value(
            value: FakeAuthRepository(currentUserId: 'u1'),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: variant.dark
                ? AppThemeConfig.darkTheme
                : AppThemeConfig.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(variant.scale)),
              child: child!,
            ),
            home: fromHome ? const Scaffold(body: Text('anterior')) : screen,
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: Text('ruta ${settings.name}')),
            ),
          ),
        ),
      ),
    );
    if (fromHome) {
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(MaterialPageRoute<void>(builder: (_) => screen));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    if (!load) return;
    trips.emit(_trip);
    await tester.pumpAndSettle();
  }

  Future<void> star(WidgetTester tester, int value) async {
    await tester.ensureVisible(find.byKey(ValueKey('star-$value')));
    await tester.tap(find.byKey(ValueKey('star-$value')));
    await tester.pumpAndSettle();
  }

  for (final v in screenVariants) {
    testWidgets('cabe a ${v.size.width.toInt()} ×${v.scale}'
        '${v.dark ? ' en oscuro' : ''}', (tester) async {
      await pump(tester, variant: v);
      expect(find.text('Pagas en efectivo'), findsOneWidget);
      expect(find.text(r'$11.000'), findsOneWidget);
      expect(find.text(r'Incluye $1.000 por penalización'), findsOneWidget);
      expect(find.text('Juan Rodríguez'), findsOneWidget);
      await star(tester, 2);
      expect(find.text('Malo'), findsOneWidget);
      expect(
        tester.getSize(find.byKey(const ValueKey('star-1'))).shortestSide,
        greaterThanOrEqualTo(48),
      );
      await tapText(tester, 'Ver detalles del viaje');
      expect(find.text('Detalles del viaje'), findsOneWidget);
      expect(find.textContaining('15/12/2026'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sin cargar cabe a ${v.size.width.toInt()} ×${v.scale}', (
      tester,
    ) async {
      await pump(tester, variant: v, load: false);
      trips.emitError(const TripUnavailableException());
      await tester.pumpAndSettle();
      expect(find.text('No pudimos cargar el resumen'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('con menos de 3 estrellas pide qué pasó antes de enviar', (
    tester,
  ) async {
    await pump(tester);
    await tapText(tester, 'Enviar calificación');
    expect(trips.ratings, isEmpty, reason: 'sin estrellas está bloqueado');

    await star(tester, 1);
    await tapText(tester, 'Enviar calificación');
    expect(find.textContaining('Escribe qué pasó'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'x' * 300);
    await tester.pumpAndSettle();
    await tapText(tester, 'Enviar calificación');
    expect(trips.ratings.single.comment, hasLength(240));
    expect(find.text('ruta /cliente/inicio'), findsOneWidget);
  });

  testWidgets('dos toques seguidos guardan una sola vez', (tester) async {
    await pump(tester);
    await star(tester, 5);
    await tester.tap(find.text('Enviar calificación'));
    await tester.tap(find.text('Enviar calificación'));
    await tester.pumpAndSettle();
    expect(trips.ratings, hasLength(1));
  });

  testWidgets('el teclado esconde el botón de abajo', (tester) async {
    await pump(tester);
    await star(tester, 2);
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.showKeyboard(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(find.text('Enviar calificación'), findsNothing);
    expect(
      tester.getRect(find.byType(TextField)).bottom,
      lessThanOrEqualTo(844 - 320),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'si no se guarda avisa, y el conductor puede reintentar o salir',
    (tester) async {
      await pump(tester, asDriver: true);
      expect(find.text('Cobras en efectivo'), findsOneWidget);
      expect(find.text('Ana Torres'), findsOneWidget);
      await star(tester, 4);
      trips.fail = true;
      await tapText(tester, 'Enviar calificación');
      expect(find.text('No se guardó tu calificación'), findsOneWidget);

      trips.fail = false;
      await tapText(tester, 'Reintentar');
      expect(trips.ratings.single.asDriver, isTrue);
      expect(find.text('ruta /conductor/inicio'), findsOneWidget);
    },
  );

  for (final v in screenVariants) {
    testWidgets('el conductor ve la comisión cobrada y su saldo $v', (
      tester,
    ) async {
      await pump(tester, asDriver: true, variant: v);
      expect(find.textContaining('Comisión'), findsNothing);
      wallet.emitCommission(
        'v1',
        const WalletMovement(
          id: 'comision_v1',
          type: WalletMovementType.commission,
          amount: -600,
          balanceAfter: 9400,
          tripFare: 6000,
          percentage: 10,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Comisión 10 % de \$6.000: \$600. Saldo: \$9.400'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('primera carrera: sin comisión', (tester) async {
    wallet.commissions['v1'] = const WalletMovement(
      id: 'comision_v1',
      type: WalletMovementType.firstTrip,
      amount: 0,
      balanceAfter: 0,
      tripFare: 6000,
    );
    await pump(tester, asDriver: true);
    expect(
      find.text('Primera carrera: sin comisión. Saldo: \$0'),
      findsOneWidget,
    );
  });

  testWidgets('el cliente no ve la comisión del conductor', (tester) async {
    wallet.commissions['v1'] = const WalletMovement(
      id: 'comision_v1',
      type: WalletMovementType.commission,
      amount: -600,
      balanceAfter: 9400,
      tripFare: 6000,
    );
    await pump(tester);
    expect(find.textContaining('Comisión'), findsNothing);
  });

  testWidgets('"Atrás" no se salta la calificación', (tester) async {
    await pump(tester, fromHome: true);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Enviar calificación'), findsOneWidget);
  });

  testWidgets('sin cargar y abierto desde el inicio, vuelve a ese mismo', (
    tester,
  ) async {
    await pump(tester, fromHome: true, load: false);
    trips.emitError(const TripUnavailableException());
    await tester.pumpAndSettle();
    await tapText(tester, 'Ir al inicio');
    expect(find.text('anterior'), findsOneWidget);
  });

  testWidgets('pregunta qué opina de Ride y si no se envía lo dice', (
    tester,
  ) async {
    feedback
      ..turn = true
      ..fail = true;
    await pump(tester);
    await star(tester, 5);
    await tapText(tester, 'Enviar calificación');
    expect(find.text('¿Qué opinas de Ride?'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Muy buena');
    await tester.pumpAndSettle();
    await tapText(tester, 'Enviar opinión');
    expect(find.text('No se pudo enviar.'), findsOneWidget);

    feedback.fail = false;
    await tapText(tester, 'Enviar opinión');
    expect(feedback.sent.single.message, 'Muy buena');
    expect(find.text('ruta /cliente/inicio'), findsOneWidget);
  });

  test('frase de pago', () {
    expect(paymentPhrase('Nequi', asDriver: false), 'Pagas con Nequi');
    expect(
      paymentPhrase('Transferencia', asDriver: true),
      'Cobras por transferencia',
    );
    expect(paymentPhrase('', asDriver: true), 'Valor del servicio');
  });
}
