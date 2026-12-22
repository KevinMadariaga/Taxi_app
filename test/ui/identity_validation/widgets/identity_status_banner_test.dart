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
    bool commissionMode = false,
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
              child: IdentityStatusBanner(
                state: state,
                commissionMode: commissionMode,
                onTap: () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  for (final v in screenVariants) {
    for (final commissionMode in [false, true]) {
      for (final state in IdentityState.values.where(
        (s) => s != IdentityState.verified,
      )) {
        testWidgets('$state (comisión: $commissionMode) sin cortes $v', (
          tester,
        ) async {
          await pump(tester, state, commissionMode: commissionMode, variant: v);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('sin validar: el título, el motivo y empezar (RF-6)', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IdentityStatusBanner(
            state: IdentityState.unverified,
            commissionMode: true,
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

  testWidgets('desde la entrada en vigor, cada estado dice el de hoy', (
    tester,
  ) async {
    for (final (state, title, action) in [
      (IdentityState.rejected, 'Validar identidad', 'Corregir'),
      (IdentityState.inReview, 'Identidad en revisión', 'Ver'),
      (IdentityState.blocked, 'Validación bloqueada', 'Ver'),
    ]) {
      await pump(tester, state, commissionMode: true);
      expect(find.text(title), findsOneWidget, reason: '$state');
      expect(find.text(action), findsOneWidget, reason: '$state');
      expect(find.textContaining('Aún no recibes'), findsOneWidget);
    }
  });

  testWidgets('fase previa: los textos de 002 RF-47', (tester) async {
    for (final (state, title, message, action) in [
      (
        IdentityState.unverified,
        'Valida tu identidad',
        'La necesitas para aceptar solicitudes. Un administrador comprobará '
            'que eres la persona de tu foto de perfil.',
        'Empezar',
      ),
      (
        IdentityState.rejected,
        'Validar identidad',
        'Revisa qué corregir y envía tus fotos de nuevo. Sin la validación no '
            'puedes aceptar solicitudes.',
        'Corregir',
      ),
      (
        IdentityState.inReview,
        'Identidad en revisión',
        'Un administrador está revisando tus fotos. Podrás aceptar '
            'solicitudes cuando las apruebe.',
        'Ver',
      ),
      (
        IdentityState.blocked,
        'Validación bloqueada',
        'Escríbenos por el chat de soporte para continuar. Sin la validación '
            'no puedes aceptar solicitudes.',
        'Ver',
      ),
    ]) {
      await pump(tester, state);
      expect(find.text(title), findsOneWidget, reason: '$state');
      expect(find.text(message), findsOneWidget, reason: '$state');
      expect(find.text(action), findsOneWidget, reason: '$state');
      for (final word in ['recib', 'membresía', 'comisión', 'saldo', 'pago']) {
        expect(find.textContaining(word), findsNothing, reason: '$state');
      }
    }
  });

  testWidgets('validada no muestra nada', (tester) async {
    await pump(tester, IdentityState.verified);
    expect(find.byType(Material), findsWidgets);
    expect(find.text('Validar identidad'), findsNothing);
  });
}
