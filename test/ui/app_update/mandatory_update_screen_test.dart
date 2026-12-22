import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/app_update/view_models/app_update_view_model.dart';
import 'package:taxi_app/ui/app_update/widgets/app_update_gate.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';

import '../../../testing/fakes/fake_app_update_repository.dart';
import '../../test_helpers/pump_screen.dart';

AppUpdate _mandatory({String? store = '1.0.14', String? message}) => AppUpdate(
  installedVersion: '1.0.13',
  storeVersion: store,
  minimumRequiredVersion: '1.0.14',
  hasUpdate: true,
  isMandatory: true,
  message: message,
);

final _long = List.filled(30, 'Un texto largo de prueba.').join(' ');

void main() {
  late int storeTaps;
  late bool storeOpens;

  final navigatorKey = GlobalKey<NavigatorState>();

  setUp(() {
    storeTaps = 0;
    storeOpens = true;
    // Como en main.dart: antes que la app, para que atrás llegue aquí primero.
    WidgetsBinding.instance.addObserver(mandatoryUpdate);
  });

  tearDown(() {
    WidgetsBinding.instance.removeObserver(mandatoryUpdate);
    mandatoryUpdate.value = null;
  });

  Future<void> pump(
    WidgetTester tester, {
    AppUpdate? update,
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
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          navigatorKey: navigatorKey,
          theme: variant.dark
              ? AppThemeConfig.darkTheme
              : AppThemeConfig.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(variant.scale)),
            child: MandatoryUpdateOverlay(child: child!),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => showMandatoryUpdate(
                    update ?? _mandatory(),
                    onUpdate: () async {
                      storeTaps++;
                      return storeOpens;
                    },
                  ),
                  child: const Text('inicio'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('inicio'));
    await tester.pumpAndSettle();
  }

  testWidgets('pantalla de marca con los textos y las versiones', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Ride'), findsOneWidget);
    expect(find.text('Hay una nueva versión de Ride'), findsOneWidget);
    expect(
      find.text('Actualiza Ride para seguir usándola con las últimas mejoras.'),
      findsOneWidget,
    );
    expect(find.text('Versión 1.0.14 · Tu versión 1.0.13'), findsOneWidget);
    expect(find.textContaining('mínimo'), findsNothing);
    final reds = {AppColores.error, AppPalette.light.errorText};
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(reds.contains(text.style?.color), isFalse, reason: text.data);
    }
  });

  testWidgets('sin la versión de la tienda solo dice la instalada', (
    tester,
  ) async {
    await pump(tester, update: _mandatory(store: null));
    expect(find.text('Tu versión 1.0.13'), findsOneWidget);
  });

  testWidgets('no se cierra con atrás y sigue al tocar Actualizar', (
    tester,
  ) async {
    await pump(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(MandatoryUpdateScreen), findsOneWidget);

    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(storeTaps, 1);
    expect(find.byType(MandatoryUpdateScreen), findsOneWidget);
    expect(find.text('inicio'), findsNothing, reason: 'no se ve la app');
  });

  Route<void> page(String text) =>
      MaterialPageRoute<void>(builder: (_) => Scaffold(body: Text(text)));

  testWidgets('lo que navega debajo no la quita ni la tapa (RF-74)', (
    tester,
  ) async {
    await pump(tester);
    final nav = navigatorKey.currentState!;
    final onTop = find.text('Actualizar').hitTestable();

    // Un conductor acepta o llega una notificación: se abre otra pantalla.
    unawaited(nav.push(page('otra')));
    await tester.pumpAndSettle();
    expect(onTop, findsOneWidget);
    expect(find.text('otra'), findsNothing, reason: 'queda debajo');

    // El viaje termina: navigateWithIntermediateLoader reemplaza la ruta.
    unawaited(nav.pushReplacement(page('reemplazo')));
    await tester.pumpAndSettle();
    expect(onTop, findsOneWidget);

    // cerrarRutasSobre y _popToHome vuelven a la raíz.
    nav.popUntil((route) => route.isFirst);
    await tester.pumpAndSettle();
    expect(onTop, findsOneWidget);
    expect(find.text('inicio'), findsNothing);
    expect(MandatoryUpdateScreen.isOpen, isTrue);
  });

  testWidgets('atrás tampoco cierra la pantalla de debajo', (tester) async {
    await pump(tester);
    unawaited(navigatorKey.currentState!.push(page('otra')));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('otra', skipOffstage: false), findsOneWidget);
    expect(find.text('Actualizar').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'el gesto de atrás predictivo tampoco saca la de debajo',
    (tester) async {
      await pump(tester);
      // La de debajo ya estaba abierta y terminó de entrar: la obligatoria
      // apaga las animaciones y una ruta a medio entrar no acepta el gesto.
      final request = mandatoryUpdate.value!;
      mandatoryUpdate.value = null;
      unawaited(navigatorKey.currentState!.push(page('otra')));
      await tester.pumpAndSettle();
      ScaffoldState below() => tester.state(
        find.ancestor(
          of: find.text('otra', skipOffstage: false),
          matching: find.byType(Scaffold, skipOffstage: false),
        ),
      );
      final state = below();
      showMandatoryUpdate(request.update, onUpdate: request.onUpdate);
      await tester.pumpAndSettle();
      expect(below(), same(state), reason: 'la de debajo no pierde su estado');

      Future<void> gesture(String method, [Object? arguments]) =>
          tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'flutter/backgesture',
            const StandardMethodCodec().encodeMethodCall(
              MethodCall(method, arguments),
            ),
            (_) {},
          );
      Map<String, Object> event(double progress) => {
        'touchOffset': [5.0, 300.0],
        'progress': progress,
        'swipeEdge': 0,
      };
      await gesture('startBackGesture', event(0));
      await gesture('updateBackGestureProgress', event(0.8));
      await gesture('commitBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('otra', skipOffstage: false), findsOneWidget);
      expect(navigatorKey.currentState!.canPop(), isTrue);

      await gesture('startBackGesture', event(0));
      await gesture('cancelBackGesture');
      await tester.pumpAndSettle();
      expect(find.text('otra', skipOffstage: false), findsOneWidget);
      expect(find.text('Actualizar').hitTestable(), findsOneWidget);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgets('pausa las animaciones de la app de debajo', (tester) async {
    bool appTickers() => TickerMode.valuesOf(
      tester.element(find.text('inicio', skipOffstage: false)),
    ).enabled;
    await pump(tester);
    expect(appTickers(), isFalse);
    expect(
      TickerMode.valuesOf(tester.element(find.text('Actualizar'))).enabled,
      isTrue,
      reason: 'la pantalla obligatoria sí anima',
    );
    mandatoryUpdate.value = null;
    await tester.pump();
    expect(appTickers(), isTrue, reason: 'sin obligatoria, igual que antes');
  });

  testWidgets('si no abre la tienda lo dice', (tester) async {
    storeOpens = false;
    await pump(tester);
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    expect(
      find.text('No se pudo abrir la tienda. Intenta nuevamente.'),
      findsOneWidget,
    );
  });

  testWidgets('no se abre dos veces', (tester) async {
    await pump(tester);
    showMandatoryUpdate(_mandatory(), onUpdate: () async => true);
    await tester.pumpAndSettle();
    expect(find.byType(MandatoryUpdateScreen), findsOneWidget);
  });

  testWidgets('barra de estado del color del fondo', (tester) async {
    for (final dark in [false, true]) {
      await pump(
        tester,
        variant: (size: const Size(390, 844), scale: 1.0, dark: dark),
      );
      final style = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find
                .descendant(
                  of: find.byType(MandatoryUpdateScreen),
                  matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
                )
                .first,
          )
          .value;
      final palette = dark ? AppPalette.dark : AppPalette.light;
      expect(style.statusBarColor, palette.brandBackground);
      expect(style.statusBarColor, isNot(AppColores.primary));
      expect(
        style.statusBarIconBrightness,
        dark ? Brightness.light : Brightness.dark,
      );
      // Para que la siguiente vuelta pueda abrirla de nuevo.
      mandatoryUpdate.value = null;
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('el crema tiene nombre en la paleta', () {
    expect(AppColores.cream, const Color(0xFFFFF4E6));
    expect(AppPalette.light.brandBackground, AppColores.cream);
    expect(AppPalette.dark.brandBackground, const Color(0xFF121417));
  });

  for (final v in screenVariants) {
    testWidgets('un texto largo se desplaza a ${v.size.width.toInt()} '
        '×${v.scale}${v.dark ? ' en oscuro' : ''}', (tester) async {
      await pump(
        tester,
        update: _mandatory(message: _long),
        variant: v,
      );
      expect(tester.takeException(), isNull);
      expect(find.text(_long), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Versión 1.0.14 · Tu versión 1.0.13'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);
      final width = tester.getSize(find.text(_long)).width;
      expect(width, lessThanOrEqualTo(480));
    });
  }

  group('al volver a la app', () {
    late FakeAppUpdateRepository updates;

    Future<void> resume(WidgetTester tester) async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    Future<void> pumpGate(WidgetTester tester) => tester.pumpWidget(
      Provider<AppUpdateRepository>.value(
        value: updates,
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: AppThemeConfig.lightTheme,
            navigatorKey: navigatorKey,
            builder: (_, child) => MandatoryUpdateOverlay(
              child: AppUpdateGate(navigatorKey: navigatorKey, child: child!),
            ),
            home: const Scaffold(body: Text('app')),
          ),
        ),
      ),
    );

    testWidgets('solo revisa si de verdad estuvo en segundo plano', (
      tester,
    ) async {
      // Cerrar el permiso que pidió el splash da inactive→resumed: no es
      // volver a la app y el splash ya revisó.
      updates = FakeAppUpdateRepository();
      await pumpGate(tester);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(updates.checks, 0);

      await resume(tester);
      expect(updates.checks, 1);
    });

    test('si la revisión falla, la siguiente vuelta revisa otra vez', () async {
      updates = FakeAppUpdateRepository()..fails = true;
      final vm = AppUpdateViewModel(
        updates: updates,
        now: () => DateTime(2026),
      );
      expect(await vm.onResumed(), isNull);
      updates
        ..fails = false
        ..update = _mandatory();
      expect(await vm.onResumed(), isNotNull);
      expect(updates.checks, 2);
    });

    testWidgets('el gate abre la obligatoria una sola vez', (tester) async {
      updates = FakeAppUpdateRepository()..update = _mandatory();
      await tester.pumpWidget(
        Provider<AppUpdateRepository>.value(
          value: updates,
          child: ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, _) => MaterialApp(
              theme: AppThemeConfig.lightTheme,
              navigatorKey: navigatorKey,
              builder: (_, child) => MandatoryUpdateOverlay(
                child: AppUpdateGate(navigatorKey: navigatorKey, child: child!),
              ),
              home: const Scaffold(body: Text('app')),
            ),
          ),
        ),
      );
      await resume(tester);
      expect(updates.checks, 1);
      expect(find.byType(MandatoryUpdateScreen), findsOneWidget);
      await resume(tester);
      expect(find.byType(MandatoryUpdateScreen), findsOneWidget);

      await tester.tap(find.text('Actualizar'));
      await tester.pumpAndSettle();
      expect(updates.storeVisits, 1);
      expect(find.byType(MandatoryUpdateScreen), findsOneWidget);
    });

    test('con una obligatoria no espera 30 minutos', () async {
      updates = FakeAppUpdateRepository()..update = _mandatory();
      final vm = AppUpdateViewModel(
        updates: updates,
        now: () => DateTime(2026),
      );
      expect(await vm.onResumed(), isNotNull);
      expect(await vm.onResumed(), isNotNull);
      expect(updates.checks, 2);
    });
  });
}
