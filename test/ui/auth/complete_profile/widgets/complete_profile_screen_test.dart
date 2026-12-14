import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/ui/auth/complete_profile/widgets/complete_profile_screen.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/use_cases/complete_profile_use_case.dart';

import '../../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../../testing/fakes/fake_session_repository.dart';
import '../../../../../testing/fakes/fake_user_repository.dart';
import '../../../../test_helpers/firebase_test_setup.dart';

Widget _app(ThemeData Function() theme) {
  // Alta nueva: todavía no hay perfil guardado.
  final users = FakeUserRepository();
  return MultiProvider(
    providers: [
      Provider<UserRepository>.value(value: users),
      Provider(
        create: (_) => CompleteProfileUseCase(
          auth: FakeAuthRepository(),
          users: users,
          session: FakeSessionRepository(),
        ),
      ),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: theme(),
        home: const CompleteProfileScreen(uid: 'u1'),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    await setupFirebaseForTests();
  });

  for (final (nombre, tema) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final tamano in [const Size(360, 640), const Size(800, 1200)]) {
      testWidgets('modo $nombre ${tamano.width.toInt()}px: flujo por pasos', (
        tester,
      ) async {
        tester.view.physicalSize = tamano;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(_app(tema));
        await tester.pumpAndSettle();

        // Paso 1: nombre y apellido.
        expect(find.text('Paso 1 de 3'), findsOneWidget);
        expect(find.text('¿Cómo te llamas?'), findsOneWidget);
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.text('Escribe tu nombre.'), findsOneWidget);
        expect(find.text('Escribe tu apellido.'), findsOneWidget);
        expect(find.text('Paso 1 de 3'), findsOneWidget);

        await tester.enterText(find.byType(TextField).at(0), 'Laura');
        await tester.pumpAndSettle();
        expect(find.text('Escribe tu nombre.'), findsNothing);
        await tester.enterText(find.byType(TextField).at(1), 'Gómez');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // Paso 2: celular.
        expect(find.text('Paso 2 de 3'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '300123');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('te faltan 4'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '3001234567');
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();

        // Paso 3: foto obligatoria.
        expect(find.text('Paso 3 de 3'), findsOneWidget);
        await tester.tap(find.text('Crear mi cuenta'));
        await tester.pumpAndSettle();
        expect(find.text('Agrega tu foto de perfil.'), findsOneWidget);

        // Atrás vuelve al paso anterior con los datos intactos.
        await tester.tap(find.byTooltip('Paso anterior'));
        await tester.pumpAndSettle();
        expect(find.text('Paso 2 de 3'), findsOneWidget);
        expect(find.text('3001234567'), findsOneWidget);
      });
    }
  }

  testWidgets(
    'teclado abierto en teléfono pequeño: sin overflow, contenido fijo y '
    'sin barra inferior',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(() => AppThemeConfig.lightTheme));
      await tester.pumpAndSettle();

      final titleTop = tester.getTopLeft(find.text('¿Cómo te llamas?')).dy;
      expect(find.text('Continuar'), findsOneWidget);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      // Un overflow haría fallar el test con una excepción de layout.
      expect(tester.takeException(), isNull);
      expect(find.text('Continuar'), findsNothing);
      expect(tester.getTopLeft(find.text('¿Cómo te llamas?')).dy, titleTop);

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Continuar'), findsOneWidget);
    },
  );
}
