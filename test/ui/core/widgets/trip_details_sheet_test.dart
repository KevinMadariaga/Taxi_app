import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';

void main() {
  Trip trip(String method) => Trip(
    id: 'v1',
    status: SolicitudEstado.enCamino,
    fare: 12000,
    paymentMethod: method,
    driver: const TripParty(
      name: 'Jairo',
      payments: PaymentAccounts(
        nequi: '3001234567',
        bank: 'Bancolombia',
        account: '123-456',
      ),
    ),
  );

  Future<void> show(
    WidgetTester tester,
    Trip t, {
    bool forDriver = false,
    bool dark = false,
  }) => tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: dark ? AppThemeConfig.darkTheme : AppThemeConfig.lightTheme,
        home: Scaffold(
          body: TripDetailsSheet(trip: t, forDriver: forDriver),
        ),
      ),
    ),
  );

  testWidgets('el cliente que paga por Nequi copia el número del conductor', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await show(tester, trip('Nequi'));
    expect(find.text('Nequi de Jairo'), findsOneWidget);
    expect(find.text('300 123 4567'), findsOneWidget);
    await tester.tap(find.text('Copiar'));
    await tester.pump();
    expect(copied, '3001234567');
    expect(find.text('Copiado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Copiar'), findsOneWidget);
  });

  testWidgets('transferencia muestra banco y número', (tester) async {
    await show(tester, trip('Transferencia'));
    expect(find.text('Transferencia · Bancolombia'), findsOneWidget);
    expect(find.text('123-456'), findsOneWidget);
  });

  testWidgets('en efectivo o para el conductor no sale', (tester) async {
    await show(tester, trip('Efectivo'));
    expect(find.text('Copiar'), findsNothing);
    await show(tester, trip('Nequi'), forDriver: true);
    expect(find.text('Copiar'), findsNothing);
  });

  testWidgets('cabe en teléfono pequeño, oscuro y con letra grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await show(tester, trip('Nequi'), dark: true);
    expect(tester.takeException(), isNull);
    expect(find.text('Copiar'), findsOneWidget);
  });
}
