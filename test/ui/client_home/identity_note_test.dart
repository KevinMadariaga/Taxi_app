import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/client_home/view_models/client_home_view_model.dart';
import 'package:taxi_app/ui/client_home/widgets/identity_note.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../testing/fakes/fake_identity_repository.dart';
import '../../../testing/fakes/fake_location_repository.dart';
import '../../../testing/fakes/fake_session_repository.dart';
import '../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';
import '../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

void main() {
  group('variantes (RF-25)', () {
    Future<List<String>> montar(
      WidgetTester tester,
      IdentityState state, {
      required bool required,
      ThemeData Function()? theme,
    }) async {
      final taps = <String>[];
      await tester.pumpWidget(
        ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            theme: (theme ?? () => AppThemeConfig.lightTheme)(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: IdentityNote(
                  state: state,
                  required: required,
                  onValidate: () => taps.add('validar'),
                  onSupport: () => taps.add('soporte'),
                ),
              ),
            ),
          ),
        ),
      );
      return taps;
    }

    final casos = {
      IdentityState.unverified: (
        'Valida tu identidad',
        'La necesitas para pedir viajes. Un administrador comprobará que eres '
            'la persona de tu foto de perfil.',
        'Pronto la necesitarás para pedir viajes. Un administrador comprobará '
            'que eres la persona de tu foto de perfil.',
        'Validar identidad',
        'validar',
      ),
      IdentityState.inReview: (
        'Identidad en revisión',
        'Un administrador está revisando tus fotos. Podrás pedir viajes '
            'cuando las apruebe.',
        'Un administrador está revisando tus fotos. Te avisaremos cuando '
            'termine.',
        'Ver estado',
        'validar',
      ),
      IdentityState.rejected: (
        'Corrige tu validación',
        'Revisa qué corregir y envía tus fotos de nuevo. Sin la validación no '
            'puedes pedir viajes.',
        'Revisa qué corregir y envía tus fotos de nuevo. Pronto la '
            'necesitarás para pedir viajes.',
        'Corregir',
        'validar',
      ),
      IdentityState.blocked: (
        'Validación bloqueada',
        'Escríbenos por el chat de soporte para continuar. Sin la validación '
            'no puedes pedir viajes.',
        'Escríbenos por el chat de soporte para continuar. Pronto la '
            'necesitarás para pedir viajes.',
        'Escribir a soporte',
        'soporte',
      ),
    };

    for (final MapEntry(key: state, value: c) in casos.entries) {
      for (final required in [true, false]) {
        testWidgets('$state, llave ${required ? 'encendida' : 'apagada'}', (
          tester,
        ) async {
          final taps = await montar(tester, state, required: required);
          expect(find.text(c.$1), findsOneWidget);
          expect(find.text(required ? c.$2 : c.$3), findsOneWidget);
          // Sin botón de cerrar: la nota no se puede ocultar.
          expect(find.byIcon(Icons.close_rounded), findsNothing);
          expect(find.byIcon(Icons.close), findsNothing);
          await tester.tap(find.text(c.$4));
          expect(taps, [c.$5]);
        });
      }
    }

    testWidgets('validada no se muestra', (tester) async {
      await montar(tester, IdentityState.verified, required: true);
      expect(find.byType(Material), findsWidgets);
      expect(find.text('Valida tu identidad'), findsNothing);
      expect(find.byType(ElevatedButton), findsNothing);
    });

    testWidgets('teléfono pequeño con letra grande, claro y oscuro', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final theme in [
        () => AppThemeConfig.lightTheme,
        () => AppThemeConfig.darkTheme,
      ]) {
        for (final state in casos.keys) {
          await montar(tester, state, required: true, theme: theme);
          expect(tester.takeException(), isNull);
        }
      }
    });
  });

  group('ClientHomeViewModel', () {
    late FakeDriverStatusRepository status;
    late FakeIdentityRepository identity;

    ClientHomeViewModel build() => ClientHomeViewModel(
      auth: FakeAuthRepository()..currentUserId = 'u1',
      users: FakeUserRepository(),
      session: FakeSessionRepository(),
      location: FakeLocationRepository(),
      favorites: FakeFavoritePlacesRepository(),
      externalApps: FakeExternalAppsRepository(),
      trips: FakeTripRepository(),
      requests: FakeTripRequestRepository(),
      support: FakeSupportChatRepository(),
      status: status,
      identity: identity,
    );

    setUp(() {
      status = FakeDriverStatusRepository();
      identity = FakeIdentityRepository();
    });

    test('sin estado: sin validar, con la llave apagada', () async {
      final vm = build();
      addTearDown(vm.dispose);
      expect(vm.identityState, isNull);
      await vm.load.execute();
      await pumpEventQueue();
      expect(vm.identityState, IdentityState.unverified);
      expect(vm.identityRequired, isFalse);
    });

    test('sigue el estado y la llave sin reiniciar (RF-10, RF-37)', () async {
      final vm = build();
      addTearDown(vm.dispose);
      await vm.load.execute();
      await pumpEventQueue();

      status.emit(const DriverStatus(identity: IdentityState.inReview));
      await identity.setClientRequirement(true);
      await pumpEventQueue();
      expect(vm.identityState, IdentityState.inReview);
      expect(vm.identityRequired, isTrue);

      status.emit(const DriverStatus(identity: IdentityState.verified));
      await pumpEventQueue();
      expect(vm.identityState, IdentityState.verified);
    });
  });
}
