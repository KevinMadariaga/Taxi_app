import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

import 'test_helpers/firebase_test_setup.dart';

Future<void> _montar(
  WidgetTester tester,
  ThemeData Function() tema,
  Widget home,
) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(theme: tema(), home: home),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    await setupFirebaseForTests();
  });

  for (final (modo, tema) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    testWidgets('confirmación devuelve la elección ($modo)', (tester) async {
      bool? resultado;
      await _montar(
        tester,
        tema,
        Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async => resultado = await mostrarConfirmacion(
                ctx,
                titulo: 'Revocar membresía',
                mensaje: 'Se desactivará el servicio de Laura.',
                accion: 'Revocar',
                peligro: true,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Revocar membresía'), findsOneWidget);
      await tester.tap(find.text('Revocar'));
      await tester.pumpAndSettle();
      expect(resultado, isTrue);

      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(resultado, isFalse);
    });
  }
}
