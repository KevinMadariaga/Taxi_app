import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/client_trip/widgets/trip_help_sheet.dart';
import 'package:taxi_app/ui/core/widgets/cancel_trip_sheet.dart';
import 'package:taxi_app/ui/core/widgets/sos_button.dart';
import 'package:taxi_app/ui/driver_trip/widgets/trip_confirm_sheets.dart';

void main() {
  Future<void> open(
    WidgetTester tester,
    void Function(BuildContext) action,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => action(context),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('terminar: dice cuánto y cómo cobrar, y solo sigue con el sí', (
    tester,
  ) async {
    final answers = <bool?>[];
    void show(BuildContext context) => showFinishSheet(
      context,
      fare: 11000,
      method: 'Efectivo',
    ).then(answers.add);

    await open(tester, show);
    expect(find.textContaining(r'cobra $11.000 en efectivo.'), findsOneWidget);
    await tester.tap(find.text('Todavía no'));
    await tester.pumpAndSettle();
    await open(tester, show);
    await tester.tap(find.text('Sí, terminar viaje'));
    await tester.pumpAndSettle();
    expect(answers, [false, true]);
  });

  testWidgets('terminar lejos: dice a qué distancia y exige el motivo', (
    tester,
  ) async {
    final answers = <String?>[];
    void show(BuildContext context) => showFinishElsewhereSheet(
      context,
      meters: 812.4,
      fare: 11000,
      method: 'Efectivo',
    ).then(answers.add);
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pumpAndSettle();
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open(tester, show);
    expect(find.textContaining('Estás a 812 m del destino.'), findsOneWidget);
    expect(find.textContaining(r'Cobra $11.000 en efectivo.'), findsOneWidget);
    await tap('Terminar viaje');
    expect(answers, isEmpty, reason: 'falta el motivo');
    await tap('El cliente pidió bajarse antes');
    await tap('Terminar viaje');

    await open(tester, show);
    await tap('Otro motivo');
    await tap('Terminar viaje');
    expect(answers, hasLength(1), reason: 'falta escribirlo');
    await tester.enterText(find.byType(TextField), ' Vía cerrada ');
    await tester.pump();
    await tap('Terminar viaje');
    await open(tester, show);
    await tap('Todavía no');
    expect(answers, ['El cliente pidió bajarse antes', 'Vía cerrada', null]);
  });

  testWidgets('terminar un viaje ajustado explica la diferencia', (
    tester,
  ) async {
    await open(
      tester,
      (context) => showFinishSheet(
        context,
        fare: 9900,
        method: 'Nequi',
        adjustment: -1100,
      ),
    );
    expect(find.textContaining(r'cobra $9.900 por Nequi.'), findsOneWidget);
    expect(find.textContaining(r'un descuento de $1.100'), findsOneWidget);
  });

  testWidgets('la ayuda cabe con letra grande y devuelve la opción', (
    tester,
  ) async {
    TripHelpOption? chosen;
    await open(
      tester,
      (context) => showTripHelpSheet(context).then((value) => chosen = value),
    );
    expect(find.text('¿En qué te ayudamos?'), findsOneWidget);
    expect(find.text('Cancelar viaje'), findsOneWidget);
    await tester.tap(find.text('Revisar o modificar mi pago'));
    await tester.pumpAndSettle();
    expect(chosen, TripHelpOption.payment);
  });

  testWidgets('cancelar a bordo: motivo, aviso del 10 % y confirmación', (
    tester,
  ) async {
    for (final reasons in [
      driverOnBoardCancelReasons,
      clientOnBoardCancelReasons,
    ]) {
      String? reason;
      await open(
        tester,
        (context) => showCancelReasonSheet(
          context,
          reasons,
        ).then((value) => reason = value),
      );
      await tester.ensureVisible(find.text('No me siento seguro'));
      await tester.tap(find.text('No me siento seguro'));
      await tester.pumpAndSettle();
      expect(reason, 'No me siento seguro');
    }

    final answers = <bool>[];
    void ask(BuildContext context) => confirmCancelTrip(
      context,
      message: onBoardPenaltyNotice,
    ).then(answers.add);
    await open(tester, ask);
    expect(find.textContaining('penalización del 10 %'), findsOneWidget);
    await tester.tap(find.text('No, seguir'));
    await tester.pumpAndSettle();
    await open(tester, ask);
    await tester.tap(find.text('Sí, cancelar'));
    await tester.pumpAndSettle();
    expect(answers, [false, true]);
  });

  testWidgets('SOS: confirma, y si no marca dice el número', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SosButton(
            onCall: () async {
              calls++;
              return false;
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('SOS'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    await tester.tap(find.text('Llamar al 123'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.textContaining('Llama manualmente al 123'), findsOneWidget);
  });
}
