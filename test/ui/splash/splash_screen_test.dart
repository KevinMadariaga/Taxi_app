import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/use_cases/resolve_startup_use_case.dart';
import 'package:taxi_app/ui/app_update/view_models/app_update_view_model.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/splash/widgets/splash_screen.dart';

import '../../../testing/fakes/fake_app_update_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

class _Startup extends Fake implements ResolveStartupUseCase {
  StartupSession session = const StartupSession(
    destination: AuthDestination.clientHome,
  );
  bool fail = false;

  @override
  Future<StartupSession> call() async =>
      fail ? throw StateError('roto') : session;
}

AppUpdate _update({required bool mandatory}) => AppUpdate(
  installedVersion: '1.0.0',
  storeVersion: '1.0.14',
  minimumRequiredVersion: mandatory ? '1.0.13' : null,
  hasUpdate: true,
  isMandatory: mandatory,
);

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeAppUpdateRepository updates;
  late _Startup startup;

  setUp(() {
    updates = FakeAppUpdateRepository();
    startup = _Startup();
    WidgetsBinding.instance.addObserver(mandatoryUpdate);
  });

  tearDown(() {
    WidgetsBinding.instance.removeObserver(mandatoryUpdate);
    mandatoryUpdate.value = null;
  });

  // El logo late sin parar: `pumpAndSettle` no terminaría.
  Future<void> wait(WidgetTester tester, [int ms = 600]) async {
    await tester.pump();
    await tester.pump(Duration(milliseconds: ms));
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> pump(
    WidgetTester tester, {
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  }) async {
    tester.view.physicalSize = variant.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppUpdateRepository>.value(value: updates),
          Provider<ResolveStartupUseCase>.value(value: startup),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: variant.dark
                ? AppThemeConfig.darkTheme
                : AppThemeConfig.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(variant.scale)),
              child: MandatoryUpdateOverlay(child: child!),
            ),
            home: SplashScreen(
              screenFor: (session) =>
                  Scaffold(body: Text('entró ${session.destination?.name}')),
            ),
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: Text('ruta ${settings.name}')),
            ),
          ),
        ),
      ),
    );
    await wait(tester);
  }

  testWidgets('muestra la marca y entra', (tester) async {
    await pump(tester);
    expect(find.textContaining('entró'), findsNothing);
    await wait(tester, 2500);
    await wait(tester);
    expect(find.text('entró clientHome'), findsOneWidget);
  });

  testWidgets('sin sesión, o si algo falla, va al login', (tester) async {
    startup.fail = true;
    await pump(tester);
    await wait(tester, 2500);
    await wait(tester);
    expect(find.text('ruta /login'), findsOneWidget);
  });

  testWidgets('la actualización opcional se puede dejar para después', (
    tester,
  ) async {
    updates.update = _update(mandatory: false);
    await pump(tester);
    await tester.tap(find.text('Más tarde'));
    await wait(tester, 2500);
    await wait(tester);
    expect(find.text('entró clientHome'), findsOneWidget);
    expect(updates.storeVisits, 0);
  });

  testWidgets('la obligatoria no deja entrar', (tester) async {
    updates.update = _update(mandatory: true);
    await pump(tester);
    expect(find.text('Más tarde'), findsNothing);
    await tester.binding.handlePopRoute();
    await wait(tester);
    expect(find.byType(MandatoryUpdateScreen), findsOneWidget);
    await tester.tap(find.text('Actualizar'));
    await wait(tester, 3000);
    await wait(tester);
    expect(updates.storeVisits, 1);
    expect(find.byType(MandatoryUpdateScreen), findsOneWidget, reason: 'sigue');
    expect(find.textContaining('entró'), findsNothing);
  });

  for (final v in screenVariants) {
    testWidgets('cabe a ${v.size.width.toInt()} ×${v.scale}'
        '${v.dark ? ' en oscuro' : ''}', (tester) async {
      updates.update = _update(mandatory: v.size.width > 390);
      await pump(tester, variant: v);
      expect(find.text('Hay una nueva versión de Ride'), findsOneWidget);
      expect(find.textContaining('1.0.14'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('al volver a la app revisa como mucho cada 30 minutos', () async {
    var now = DateTime(2026);
    updates.update = _update(mandatory: false);
    final vm = AppUpdateViewModel(updates: updates, now: () => now);
    expect(await vm.onResumed(), isNotNull);
    now = now.add(const Duration(minutes: 29));
    expect(await vm.onResumed(), isNull);
    now = now.add(const Duration(minutes: 1));
    expect(await vm.onResumed(), isNotNull);
    expect(updates.checks, 2);
  });
}
