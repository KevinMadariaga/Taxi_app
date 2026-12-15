import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/ui/driver_trip/widgets/pickup_code_sheet.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  late bool? closedWith;
  late List<String> sent;

  Future<void> open(
    WidgetTester tester,
    Future<Result<PickupCodeResult>> Function() validate, {
    Size size = const Size(390, 844),
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
    addTearDown(tester.view.reset);
    closedWith = null;
    sent = [];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => closedWith = await showPickupCodeSheet(
                context,
                chat: const Text('Chat'),
                onValidate: (code) {
                  sent.add(code);
                  return validate();
                },
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String code) async {
    await tester.enterText(find.byType(TextField), code);
    await tester.tap(find.text('Validar código'));
    await tester.pumpAndSettle();
  }

  testWidgets('con el código correcto se cierra', (tester) async {
    await open(tester, () async => const Result.ok(PickupCodeResult.correct));
    await submit(tester, '4827');
    expect(sent, ['4827']);
    expect(closedWith, isTrue);
    expect(find.text('Validar código'), findsNothing);
  });

  testWidgets('incompleto no se envía', (tester) async {
    await open(tester, () async => const Result.ok(PickupCodeResult.correct));
    await submit(tester, '48');
    expect(sent, isEmpty);
    expect(find.text('Ingresa los 4 dígitos.'), findsOneWidget);
  });

  testWidgets('incorrecto: avisa, vacía las casillas y al escribir se quita', (
    tester,
  ) async {
    await open(tester, () async => const Result.ok(PickupCodeResult.incorrect));
    await submit(tester, '1111');
    expect(find.textContaining('Código incorrecto'), findsOneWidget);
    expect(find.text('1'), findsNothing);
    await tester.enterText(find.byType(TextField), '4');
    await tester.pump();
    expect(find.textContaining('Código incorrecto'), findsNothing);
  });

  testWidgets('sin conexión no se queda cargando', (tester) async {
    await open(tester, () async => Result.error(Exception('sin red')));
    await submit(tester, '4827');
    expect(find.textContaining('Revisa tu conexión'), findsOneWidget);
    expect(find.text('Validar código'), findsOneWidget);
  });

  testWidgets('teléfono pequeño con el teclado abierto: todo a la vista', (
    tester,
  ) async {
    await open(
      tester,
      () async => const Result.ok(PickupCodeResult.incorrect),
      size: const Size(360, 640),
      keyboard: 250,
    );
    await submit(tester, '1111');
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(find.text('Validar código')).bottom,
      lessThan(640 - 250),
    );
  });
}
