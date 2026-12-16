import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/core/theme/theme_controller.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/activacion_servicio_view.dart';

import 'test_helpers/firebase_test_setup.dart';

Future<void> _montar(
  WidgetTester tester,
  ThemeData Function() tema,
  Widget home, {
  bool esperar = true,
}) async {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => ThemeController(),
      child: ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(theme: tema(), home: home),
      ),
    ),
  );
  if (esperar) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUpAll(() async {
    await setupFirebaseForTests();
  });

  for (final (modo, tema) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    testWidgets('activación del servicio ($modo)', (tester) async {
      await _montar(
        tester,
        tema,
        const ActivacionServicioView(),
        esperar: false,
      );
      expect(find.text('Activa tu servicio'), findsOneWidget);
      expect(find.text('REQUISITOS'), findsOneWidget);
      expect(find.text('Documentos al día'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Bancolombia'), 200);
      expect(find.text('Un administrador lo revisa'), findsOneWidget);
      expect(find.text('Enviar comprobante por WhatsApp'), findsOneWidget);
    });

    testWidgets('bienvenida del conductor ($modo)', (tester) async {
      var volvio = false;
      await _montar(
        tester,
        tema,
        Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () => mostrarBienvenidaConductorDialog(
                ctx,
                onVolverCliente: () => volvio = true,
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Bienvenido a Ride'), findsOneWidget);
      expect(find.text('Activar servicio'), findsOneWidget);
      expect(find.text('Envía el comprobante'), findsOneWidget);
      await tester.ensureVisible(find.text('Volver a ser cliente'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a ser cliente'));
      expect(volvio, isTrue);
    });
  }
}
