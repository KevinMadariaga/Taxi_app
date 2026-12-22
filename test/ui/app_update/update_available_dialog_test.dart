import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/app_update/widgets/update_available_dialog.dart';

import '../../test_helpers/pump_screen.dart';

AppUpdate _optional({
  String? title,
  String? message,
  String? store = '1.0.14',
}) => AppUpdate(
  installedVersion: '1.0.13',
  storeVersion: store,
  hasUpdate: true,
  isMandatory: false,
  title: title,
  message: message,
);

final _long = List.filled(30, 'Un texto largo de prueba.').join(' ');

void main() {
  bool? result;

  Future<void> pump(
    WidgetTester tester, {
    AppUpdate? update,
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  }) async {
    result = null;
    tester.view.physicalSize = variant.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          theme: variant.dark
              ? AppThemeConfig.darkTheme
              : AppThemeConfig.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(variant.scale)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: TextButton(
                  onPressed: () async => result = await showUpdateDialog(
                    context,
                    update ?? _optional(),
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

  testWidgets('textos de Remote Config y versiones', (tester) async {
    await pump(
      tester,
      update: _optional(title: 'Nueva', message: 'Mejoras.'),
    );
    expect(find.text('Nueva'), findsOneWidget);
    expect(find.text('Mejoras.'), findsOneWidget);
    expect(find.text('Versión 1.0.14 · Tu versión 1.0.13'), findsOneWidget);
  });

  testWidgets('sin claves, los textos por defecto', (tester) async {
    await pump(tester, update: _optional(title: ' ', store: null));
    expect(find.text('Hay una nueva versión de Ride'), findsOneWidget);
    expect(
      find.text('Actualiza Ride para seguir usándola con las últimas mejoras.'),
      findsOneWidget,
    );
    expect(find.text('Tu versión 1.0.13'), findsOneWidget);
  });

  testWidgets('"Más tarde" a la izquierda y "Actualizar" a la derecha', (
    tester,
  ) async {
    await pump(tester);
    final later = tester.getCenter(find.text('Más tarde'));
    final update = tester.getCenter(find.text('Actualizar'));
    expect(later.dx, lessThan(update.dx));
    expect(later.dy, update.dy);

    await tester.tap(find.text('Actualizar'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('se cierra con "Más tarde", atrás y tocando fuera', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.text('Más tarde'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('inicio'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Más tarde'), findsNothing);
    expect(result, isFalse);

    await tester.tap(find.text('inicio'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(385, 835));
    await tester.pumpAndSettle();
    expect(find.text('Más tarde'), findsNothing);
    expect(result, isFalse);
  });

  for (final v in screenVariants) {
    testWidgets('un texto largo se desplaza a ${v.size.width.toInt()} '
        '×${v.scale}${v.dark ? ' en oscuro' : ''}', (tester) async {
      await pump(
        tester,
        update: _optional(message: _long),
        variant: v,
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Versión 1.0.14 · Tu versión 1.0.13'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(tester.takeException(), isNull);
      final card = find
          .descendant(of: find.byType(Dialog), matching: find.byType(Material))
          .first;
      expect(tester.getSize(card).width, lessThanOrEqualTo(400));
    });
  }
}
