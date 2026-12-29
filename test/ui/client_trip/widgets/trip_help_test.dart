import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/report/report_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/client_trip/widgets/driver_report_screen.dart';
import 'package:taxi_app/ui/client_trip/widgets/trip_status_screen.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/core/widgets/waiting_sheet.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/ui/trip_chat/widgets/chat_shortcut.dart';

import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../../testing/fakes/fake_report_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';

void main() {
  void phone(WidgetTester tester, {double text = 1}) {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }

  testWidgets('reporte: pide un motivo, y si falla deja reintentar', (
    tester,
  ) async {
    phone(tester, text: 1.3);
    final reports = FakeReportRepository()..fail = true;
    await tester.pumpWidget(
      Provider<ReportRepository>.value(
        value: reports,
        child: const MaterialApp(
          home: DriverReportScreen(
            tripId: 'v1',
            clientId: 'u1',
            driverName: 'Juan',
          ),
        ),
      ),
    );
    Future<void> send() async {
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
    }

    await send();
    expect(
      find.byType(SnackBar),
      findsNothing,
      reason: 'sin motivo, bloqueado',
    );

    await tester.ensureVisible(find.text('Cobro incorrecto'));
    await tester.tap(find.text('Cobro incorrecto'));
    await tester.enterText(find.byType(TextField), ' Cobró de más ');
    await send();
    expect(find.byType(SnackBar), findsOneWidget);

    // El aviso tapa el botón unos segundos.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    reports.fail = false;
    await send();
    expect(find.text('Reporte enviado'), findsOneWidget);
    expect(reports.reports.single.reasons, ['Cobro incorrecto']);
    expect(reports.reports.single.comment, 'Cobró de más');
    expect(tester.takeException(), isNull);
  });

  testWidgets('estado y detalles caben en un teléfono pequeño', (tester) async {
    phone(tester, text: 1.3);
    final trips = FakeTripRepository();
    final alerts = FakeTripAlertsRepository();
    final vm = ClientTripViewModel(
      tripId: 'v1',
      trips: trips,
      routes: FakeRouteRepository(),
      cache: FakeTripCacheRepository(),
      alerts: alerts,
      externalApps: FakeExternalAppsRepository(),
      penalties: FakePenaltyRepository(),
      location: FakeLocationRepository(),
      chat: TripChatViewModel(
        tripId: 'v1',
        currentUserId: 'u1',
        otherPartyLabel: 'conductor',
        chats: FakeTripChatRepository(),
        alerts: alerts,
      ),
    );
    vm.trip = const Trip(
      id: 'v1',
      status: SolicitudEstado.enCamino,
      driver: TripParty(
        name: 'Juan Sebastián Rodríguez Castellanos',
        plate: 'ABC123',
        vehicleModel: 'Chevrolet Spark GT',
        vehicleColor: 'Rojo',
      ),
      fare: 1250000,
      paymentMethod: 'Transferencia',
    );
    await tester.pumpWidget(MaterialApp(home: TripStatusScreen(vm: vm)));
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(3));
    await tester.scrollUntilVisible(find.text('Vas hacia el vehículo'), 100);
    expect(tester.takeException(), isNull);

    for (final forDriver in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TripDetailsSheet(trip: vm.trip, forDriver: forDriver),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    vm.dispose();
  });

  testWidgets('la espera muestra el mensaje sin leer y abre el chat', (
    tester,
  ) async {
    phone(tester, text: 1.3);
    final chats = FakeTripChatRepository();
    final chat = TripChatViewModel(
      tripId: 'v1',
      currentUserId: 'c1',
      otherPartyLabel: 'cliente',
      chats: chats,
      alerts: FakeTripAlertsRepository(),
    )..init();
    addTearDown(chat.dispose);
    var opened = 0;
    var more = 0;
    for (final theme in [
      () => AppThemeConfig.lightTheme,
      () => AppThemeConfig.darkTheme,
    ]) {
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Material(
              child: WaitingSheet(
                title: 'En espera del cliente',
                message: 'Esperando que el cliente confirme.',
                action: 'Comenzar ruta',
                onAction: null,
                secondsLeft: 30,
                error: 'No se pudo dar más tiempo. Revisa tu conexión.',
                onMoreTime: () => more++,
                chat: ChatShortcut(chat: chat, onTap: () => opened++),
              ),
            ),
          ),
          builder: (_, child) => MaterialApp(theme: theme(), home: child),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    expect(find.text('Escribirle al cliente'), findsOneWidget);
    chats.emit(const [
      ChatMessage(id: '1', senderId: 'u1', text: 'Espérame, ya bajo'),
    ]);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Espérame, ya bajo'));
    await tester.tap(find.text('Espérame, ya bajo'));
    await tester.ensureVisible(find.text('Dar 3 minutos más'));
    await tester.tap(find.text('Dar 3 minutos más'));
    expect((opened, more), (1, 1));
  });
}
