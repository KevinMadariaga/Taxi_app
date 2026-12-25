import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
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

  group('registro y tarjeta (004 RF-25, RF-41)', () {
    Future<void> pumpNotice(
      WidgetTester tester,
      StatusNotice notice, {
      VoidCallback? onTap,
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
            // En el inicio va sobre el mapa sin límite de alto; en Cuenta,
            // dentro de la lista.
            home: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: StatusBanner(notice: notice, onTap: onTap ?? () {}),
              ),
            ),
          ),
        ),
      );
    }

    test('registro: por enviar, en revisión y por corregir con el motivo', () {
      final send = registrationNotice(RegistrationState.unconfirmed)!;
      expect(send.title, 'Envía tu registro de conductor');
      expect(
        send.message,
        'Para recibir y aceptar viajes, registra tus datos, tu vehículo y su '
        'tarjeta de propiedad. Un administrador lo revisará.',
      );
      expect(send.action, 'Enviar registro');

      final review = registrationNotice(RegistrationState.pending)!;
      expect(review.title, 'Tu registro de conductor está en revisión');
      expect(
        review.message,
        'Un administrador revisará tus datos, tu vehículo y tu tarjeta de '
        'propiedad. Te avisaremos cuando termine.',
      );
      expect(review.action, isNull);

      final fix = registrationNotice(
        RegistrationState.rejected,
        reason: 'La placa no se lee',
      )!;
      expect(fix.title, 'Revisa tu registro de conductor');
      expect(
        fix.message,
        'Un administrador encontró algo por corregir: La placa no se lee.',
      );
      expect(fix.action, 'Corregir registro');

      expect(registrationNotice(RegistrationState.none), isNull);
      expect(registrationNotice(RegistrationState.blocked), isNull);
      expect(registrationNotice(RegistrationState.approved), isNull);
    });

    test('tarjeta: cada variante por exigencia y fase', () {
      StatusNotice card(
        CardState state, {
        bool requiresCard = false,
        bool commissionMode = false,
        String vehicleType = 'carro',
      }) => cardNotice(
        state: state,
        vehicleType: vehicleType,
        requiresCard: requiresCard,
        commissionMode: commissionMode,
        reason: 'Foto borrosa.',
      );

      for (final (requiresCard, commissionMode, message) in [
        (
          false,
          false,
          'Sube la tarjeta de propiedad de tu moto para seguir aceptando '
              'solicitudes. Pronto será obligatoria.',
        ),
        (
          false,
          true,
          'Sube la tarjeta de propiedad de tu moto para seguir recibiendo '
              'solicitudes. Pronto será obligatoria.',
        ),
        (
          true,
          false,
          'Sube la tarjeta de propiedad de tu moto para aceptar solicitudes.',
        ),
        (
          true,
          true,
          'Sube la tarjeta de propiedad de tu moto para recibir solicitudes.',
        ),
      ]) {
        for (final state in [CardState.none, CardState.approved]) {
          final n = card(
            state,
            requiresCard: requiresCard,
            commissionMode: commissionMode,
            vehicleType: 'moto',
          );
          expect(n.title, 'Sube la tarjeta de propiedad');
          expect(n.message, message);
          expect(n.action, 'Subir tarjeta');
        }
      }

      for (final (requiresCard, commissionMode, message) in [
        (
          false,
          false,
          'Un administrador la revisará. Mientras tanto sigues aceptando '
              'solicitudes.',
        ),
        (
          false,
          true,
          'Un administrador la revisará. Mientras tanto sigues recibiendo '
              'solicitudes.',
        ),
        (
          true,
          false,
          'Podrás aceptar solicitudes con este vehículo cuando un '
              'administrador la apruebe.',
        ),
        (
          true,
          true,
          'Podrás recibir solicitudes con este vehículo cuando un '
              'administrador la apruebe.',
        ),
      ]) {
        final n = card(
          CardState.inReview,
          requiresCard: requiresCard,
          commissionMode: commissionMode,
        );
        expect(n.title, 'Tarjeta en revisión');
        expect(n.message, message);
        expect(n.action, isNull);
      }

      final rejected = card(CardState.rejected, requiresCard: true);
      expect(rejected.title, 'Revisa tu tarjeta de propiedad');
      expect(
        rejected.message,
        'Un administrador encontró algo por corregir: Foto borrosa. Toma las '
        'fotos de nuevo.',
      );
      expect(rejected.action, 'Subir de nuevo');
    });

    testWidgets('sin botón cuando no hay acción; con botón, lo llama', (
      tester,
    ) async {
      await pumpNotice(tester, registrationNotice(RegistrationState.pending)!);
      expect(find.byType(ElevatedButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);

      var taps = 0;
      await pumpNotice(
        tester,
        cardNotice(
          state: CardState.none,
          vehicleType: 'carro',
          requiresCard: false,
          commissionMode: false,
        ),
        onTap: () => taps++,
      );
      await tester.tap(find.text('Subir tarjeta'));
      expect(taps, 1);
    });

    for (final v in screenVariants) {
      testWidgets('sin cortes $v', (tester) async {
        for (final notice in [
          registrationNotice(RegistrationState.unconfirmed)!,
          registrationNotice(
            RegistrationState.rejected,
            reason: 'La foto del vehículo no se ve y la placa no coincide',
          )!,
          cardNotice(
            state: CardState.rejected,
            vehicleType: 'moto',
            requiresCard: true,
            commissionMode: true,
            reason: 'El reverso salió cortado',
          ),
        ]) {
          await pumpNotice(tester, notice, variant: v);
          expect(tester.takeException(), isNull);
        }
      });
    }
  });
}
