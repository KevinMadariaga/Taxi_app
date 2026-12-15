import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/core/widgets/fare_field.dart';

void main() {
  Future<void> pump(WidgetTester tester, {double textScale = 1}) =>
      tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FareField(
                  controller: TextEditingController(text: '8.000'),
                  error: null,
                  onChanged: () {},
                  onSubmitted: () {},
                ),
              ),
            ),
          ),
        ),
      );

  double textWidth(WidgetTester tester) => tester
      .state<EditableTextState>(find.byType(EditableText))
      .renderEditable
      .getMaxIntrinsicWidth(double.infinity);

  testWidgets('el cuadro mide lo que mide el número, centrado', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester);
    final field = find.byType(TextField);
    final short = tester.getSize(field).width;
    expect(short, lessThan(260));
    expect(tester.getCenter(field).dx, moreOrLessEquals(195, epsilon: 1));

    await tester.enterText(field, '120000');
    await tester.pumpAndSettle();
    expect(find.text('120.000'), findsOneWidget);
    expect(tester.getSize(field).width, greaterThan(short));
    expect(
      tester.getSize(find.byType(EditableText)).width,
      greaterThanOrEqualTo(textWidth(tester) - 1),
    );
  });

  testWidgets('con letra grande no se sale de un teléfono pequeño', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TextField)).width, lessThan(281));
  });
}
