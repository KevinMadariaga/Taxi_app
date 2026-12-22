import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_status_banner.dart';

import '../../../test_helpers/pump_screen.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    IdentityState state, {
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
          theme: variant.dark
              ? AppThemeConfig.darkTheme
              : AppThemeConfig.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(variant.scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: IdentityStatusBanner(state: state, onTap: () {}),
            ),
          ),
        ),
      ),
    );
  }

  for (final v in screenVariants) {
    for (final state in IdentityState.values.where(
      (s) => s != IdentityState.verified,
    )) {
      testWidgets('$state sin cortes $v', (tester) async {
        await pump(tester, state, variant: v);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sin validar: "Validar identidad", el motivo y empezar (RF-6)', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdentityStatusBanner(
            state: IdentityState.unverified,
            onTap: () => taps++,
          ),
        ),
      ),
    );
    expect(find.text('Validar identidad'), findsOneWidget);
    expect(find.textContaining('no recibes solicitudes'), findsOneWidget);
    await tester.tap(find.text('Empezar'));
    expect(taps, 1);
  });

  testWidgets('cada estado dice el suyo', (tester) async {
    for (final (state, title, action) in [
      (IdentityState.rejected, 'Validar identidad', 'Corregir'),
      (IdentityState.inReview, 'Identidad en revisión', 'Ver'),
      (IdentityState.blocked, 'Validación bloqueada', 'Ver'),
    ]) {
      await pump(tester, state);
      expect(find.text(title), findsOneWidget, reason: '$state');
      expect(find.text(action), findsOneWidget, reason: '$state');
    }
  });

  testWidgets('validada no muestra nada', (tester) async {
    await pump(tester, IdentityState.verified);
    expect(find.byType(Material), findsWidgets);
    expect(find.text('Validar identidad'), findsNothing);
  });
}
