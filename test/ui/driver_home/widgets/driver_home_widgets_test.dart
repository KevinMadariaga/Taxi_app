import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/ui/driver_home/widgets/counteroffer_sheet.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_dialogs.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_header.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_sheet.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  const request = OpenTripRequest(
    id: 'a',
    clientId: 'cli',
    pickup: Coordinates(10, 10),
    pickupAddress: 'Carrera 7 con calle 21, barrio El Centro, junto al parque',
    fare: 10000,
    distanceKm: 0.35,
  );

  const farther = OpenTripRequest(
    id: 'b',
    clientId: 'cli2',
    pickup: Coordinates(10.01, 10),
    destinationAddress: 'Terminal de transportes',
    fare: 12000,
    distanceKm: 1.2,
  );

  Future<BuildContext> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) {
                ctx = c;
                return child;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return ctx;
  }

  for (final size in [const Size(320, 568), const Size(800, 1280)]) {
    testWidgets('las piezas del inicio entran en ${size.width}', (
      tester,
    ) async {
      var opened = '';
      var taps = 0;
      Future<void> show({
        required bool connected,
        List<OpenTripRequest> requests = const [],
      }) => pump(
        tester,
        MediaQuery(
          // Letra grande del sistema.
          data: MediaQueryData(
            size: size,
            textScaler: const TextScaler.linear(1.3),
          ),
          child: Column(
            children: [
              const DriverHeader(
                name: 'Maximiliano Hernández Castellanos',
                photoUrl: null,
                rating: 4.5,
                ratingCount: 12,
              ),
              const Spacer(),
              DriverSheet(
                isConnected: connected,
                isLoading: false,
                isMoto: false,
                requests: requests,
                isNew: (r) => r.id == 'a',
                onToggleConnection: () => taps++,
                onOpenRequest: (r) => opened = r.id,
              ),
            ],
          ),
        ),
        size: size,
      );

      await show(connected: false);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Conectarme'));
      expect(taps, 1);

      await show(connected: true);
      await tester.pumpAndSettle();
      expect(find.text('Estás conectado'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      expect(taps, 2);

      // Con solicitudes manda el listado: sin interruptor a la vista.
      await show(connected: true, requests: const [request, farther]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('2 solicitudes cerca'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
      await tester.tap(find.text('a 350 m'));
      expect(opened, 'a');

      // Bajando la hoja se puede desconectar igual.
      await tester.fling(
        find.text('2 solicitudes cerca'),
        const Offset(0, 120),
        800,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(Switch));
      expect(taps, 3);
      await tester.tap(find.text('Ver 2 solicitudes cerca'));
      await tester.pumpAndSettle();
      expect(find.text('a 350 m'), findsOneWidget);
    });

    testWidgets('el aviso de ubicación entra en ${size.width}', (tester) async {
      final ctx = await pump(tester, const SizedBox(), size: size);
      final answer = explainBackgroundLocation(ctx);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Activar ubicación'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });
  }

  // Teléfono pequeño, grande y tablet, con letra grande del sistema.
  for (final size in [
    const Size(320, 568),
    const Size(430, 932),
    const Size(800, 1280),
  ]) {
    Future<BuildContext> pumpLarge(WidgetTester tester) => pump(
      tester,
      MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: const TextScaler.linear(1.3),
        ),
        child: const SizedBox(),
      ),
      size: size,
    );

    testWidgets('sin saldo: mensaje aprobado, monto y Abonar en '
        '${size.width} (RF-19)', (tester) async {
      final ctx = await pumpLarge(tester);
      final answer = showRechargeNeeded(ctx, required: 2500);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text('Abona a tus comisiones para aceptar nuevas solicitudes'),
        findsOneWidget,
      );
      expect(find.textContaining(r'$2.500'), findsOneWidget);
      await tester.tap(find.text('Abonar'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });

    testWidgets('primera carrera: sin comisión, valor completo en '
        '${size.width} (RF-58)', (tester) async {
      final ctx = await pumpLarge(tester);
      final answer = showFirstTripNotice(ctx);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(
          'Por ser tu primera carrera no pagas comisión: cobra al cliente '
          'el valor completo.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(await answer, isFalse);
    });

    testWidgets('primera completada: abonar, con el mínimo, en '
        '${size.width} (RF-59)', (tester) async {
      final ctx = await pumpLarge(tester);
      final answer = showFirstTripDone(ctx);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.textContaining(
          'Para aceptar más solicitudes, abona a tus comisiones',
        ),
        findsOneWidget,
      );
      expect(find.textContaining(r'$2.000'), findsOneWidget);
      expect(find.textContaining('créditos'), findsNothing);
      await tester.tap(find.text('Abonar'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });
  }

  group('contraoferta', () {
    late FakeTripRequestRepository trips;
    late DriverHomeViewModel vm;

    Future<void> open(WidgetTester tester) async {
      trips = FakeTripRequestRepository();
      final users = FakeUserRepository();
      vm = DriverHomeViewModel(
        penalties: FakePenaltyRepository(),
        finishedTrips: FakeTripRepository(),
        support: FakeSupportChatRepository(),
        auth: FakeAuthRepository(currentUserId: 'c1'),
        users: users,
        trips: trips,
        presence: FakeDriverPresenceRepository(),
        location: FakeLocationRepository(),
        routes: FakeRouteRepository(),
        alerts: FakeTripAlertsRepository(),
        session: FakeSessionRepository(),
        // Validado: ofertar llega al servidor (002 RF-48).
        status: FakeDriverStatusRepository(
          status: const DriverStatus(identity: IdentityState.verified),
        ),
        wallet: FakeWalletRepository(),
      )..start();
      users.emitDriver(
        const DriverProfile(
          id: 'c1',
          name: 'Ana',
          isConnected: true,
          rating: 5,
          ratingCount: 1,
        ),
      );
      final ctx = await pump(tester, const SizedBox());
      vm.openRequest(request);
      showCounterofferSheet(ctx, vm);
      await tester.pumpAndSettle();
    }

    // Al final del cuerpo: el latido de presencia es un Timer vivo.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      vm.dispose();
    }

    testWidgets('envía el valor sugerido y la confirmación se cierra sola', (
      tester,
    ) async {
      await open(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '11.000');
      // El teclado solo sale al tocar el campo.
      expect(tester.testTextInput.isVisible, isFalse);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue);
      await tester.tap(find.text('\$12.000'));
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(trips.calls, contains('contraoferta:a:12000'));
      expect(find.text('Contraoferta enviada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Contraoferta enviada'), findsNothing);
      await close(tester);
    });

    testWidgets('se puede escribir otro valor, pero no vacío', (tester) async {
      await open(tester);
      final send = find.widgetWithText(ElevatedButton, 'Enviar contraoferta');
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(find.text('Ingresa un valor válido'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '13500');
      await tester.pump();
      expect(find.text('13.500'), findsOneWidget);
      await tester.tap(send);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(trips.calls, contains('contraoferta:a:13500'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await close(tester);
    });

    testWidgets('si falla, la hoja sigue abierta y dice por qué', (
      tester,
    ) async {
      await open(tester);
      trips.writeResult = Result.error(Exception('sin red'));
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Revisa tu conexión'), findsOneWidget);
      await close(tester);
    });

    testWidgets('sin saldo, la hoja se cierra y queda el motivo', (
      tester,
    ) async {
      await open(tester);
      trips.writeResult = const Result.error(
        InsufficientBalanceException(2500),
      );
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tu contraoferta'), findsNothing);
      expect(find.text('Contraoferta enviada'), findsNothing);
      expect(
        (vm.sendCounteroffer.result as Error).error,
        isA<InsufficientBalanceException>(),
      );
      await close(tester);
    });

    testWidgets('si la solicitud se pierde, la hoja se cierra sola', (
      tester,
    ) async {
      // Porque el servidor avisa, y porque al enviar ya no estaba.
      for (final onSend in [false, true]) {
        await open(tester);
        expect(find.text('Tu contraoferta'), findsOneWidget);
        if (onSend) {
          trips.writeResult = const Result.error(RequestUnavailableException());
          await tester.tap(
            find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
          );
        } else {
          trips.emitAvailability(RequestAvailability.unavailable);
        }
        await tester.pumpAndSettle();
        expect(find.text('Tu contraoferta'), findsNothing);
        expect(find.text('Contraoferta enviada'), findsNothing);
        await close(tester);
      }
    });
  });
}
