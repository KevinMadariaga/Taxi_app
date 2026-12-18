import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/widgets/campos_modelo_color.dart';

import '../test_helpers/pump_screen.dart';

void main() {
  late TextEditingController color;

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    color = TextEditingController();
    addTearDown(color.dispose);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: AppThemeConfig.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: CamposModeloColor(
                modeloController: TextEditingController(),
                colorController: color,
                tipo: 'carro',
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> elegirOtro(WidgetTester tester) async {
    await tapText(tester, 'Elige el color');
    // Es la última de la lista: se baja en el menú abierto.
    await tester.scrollUntilVisible(
      find.text('Otro'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, 'Otro');
  }

  testWidgets('si el color llega de afuera tras elegir "Otro", la lista lo '
      'muestra', (tester) async {
    await pump(tester);
    await elegirOtro(tester);
    expect(find.text('Escribe el color'), findsOneWidget);

    // El perfil cargó después: no estaba escribiendo.
    color.text = 'Blanco';
    await tester.pumpAndSettle();
    expect(find.text('Escribe el color'), findsNothing);
    expect(find.text('Blanco'), findsOneWidget);
  });

  testWidgets('escribiendo en "Otro" no salta a la lista', (tester) async {
    await pump(tester);
    await elegirOtro(tester);
    await tester.enterText(
      find.widgetWithText(TextField, 'Escribe el color'),
      'Gris',
    );
    await tester.pumpAndSettle();
    // Sigue en "Otro" aunque "Gris" esté en la lista: iba a "Gris oscuro".
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Gris'), findsOneWidget);
  });
}
