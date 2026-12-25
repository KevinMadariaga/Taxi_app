import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/ui/confirm_trip/widgets/confirm_trip_submit_bar.dart';
import 'package:taxi_app/ui/confirm_trip/widgets/identity_required_dialog.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_create_trip_use_case.dart';
import '../../../testing/fakes/fake_location_repository.dart';
import '../../../testing/fakes/fake_penalty_repository.dart';
import '../../../testing/fakes/fake_route_repository.dart';

void main() {
  const punto = LocationModel(position: LatLng(8.24, -73.35));

  group('diálogo de RF-7', () {
    Future<List<IdentityDialogChoice?>> abrir(
      WidgetTester tester,
      IdentityState state,
    ) async {
      final choices = <IdentityDialogChoice?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  choices.add(await showIdentityRequiredDialog(context, state)),
              child: const Text('abrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      return choices;
    }

    final casos = {
      IdentityState.unverified: (
        'Valida tu identidad para pedir viajes',
        'Por la seguridad de todos, un administrador de Ride comprueba que '
            'eres la persona de tu foto de perfil. Te pediremos 3 fotos de tu '
            'cara con la cámara.',
        'Ahora no',
        'Validar identidad',
        IdentityDialogChoice.validate,
      ),
      IdentityState.rejected: (
        'Corrige tu validación para pedir viajes',
        'Un administrador revisó tus fotos y hay algo por corregir. Mira el '
            'motivo y envíalas de nuevo.',
        'Ahora no',
        'Corregir',
        IdentityDialogChoice.validate,
      ),
      IdentityState.inReview: (
        'Tus fotos están en revisión',
        'Podrás pedir viajes cuando un administrador las apruebe. Te '
            'avisaremos cuando termine.',
        'Entendido',
        'Ver estado',
        IdentityDialogChoice.validate,
      ),
      IdentityState.blocked: (
        'Tu validación está bloqueada',
        'Usaste los 3 intentos. Escríbenos por el chat de soporte para '
            'continuar.',
        'Ahora no',
        'Escribir a soporte',
        IdentityDialogChoice.support,
      ),
    };

    for (final MapEntry(key: state, value: c) in casos.entries) {
      testWidgets('$state: textos y botones', (tester) async {
        final choices = await abrir(tester, state);
        expect(find.text(c.$1), findsOneWidget);
        expect(find.text(c.$2), findsOneWidget);
        expect(find.text(c.$3), findsOneWidget);
        await tester.tap(find.text(c.$4));
        await tester.pumpAndSettle();
        expect(choices, [c.$5]);
      });

      testWidgets('$state: el secundario cierra sin elegir', (tester) async {
        final choices = await abrir(tester, state);
        await tester.tap(find.text(c.$3));
        await tester.pumpAndSettle();
        expect(choices, [null]);
        expect(find.text(c.$1), findsNothing);
      });
    }

    testWidgets('en revisión no ofrece enviar otra vez', (tester) async {
      await abrir(tester, IdentityState.inReview);
      expect(find.text('Validar identidad'), findsNothing);
      expect(find.text('Corregir'), findsNothing);
    });

    testWidgets('validada no muestra nada', (tester) async {
      final choices = await abrir(tester, IdentityState.verified);
      expect(find.byType(AlertDialog), findsNothing);
      expect(choices, [null]);
    });

    testWidgets('con letra grande en un teléfono pequeño no se desborda', (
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
        // El tema usa `.sp`: se construye dentro de ScreenUtilInit.
        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, _) => MaterialApp(
              theme: theme(),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showIdentityRequiredDialog(
                    context,
                    IdentityState.unverified,
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Ahora no'));
        await tester.pumpAndSettle();
      }
    });
  });

  group('al pedir', () {
    Future<(FakeCreateTripUseCase, List<String>, List<String>)> montar(
      WidgetTester tester,
      Result<CreateTripOutcome> outcome,
    ) async {
      final trips = FakeCreateTripUseCase()..outcome = outcome;
      final created = <String>[];
      final pushed = <String>[];
      final vm = ConfirmTripViewModel(
        penalties: FakePenaltyRepository(),
        clientId: 'u1',
        origin: punto,
        destination: punto,
        vehicle: VehicleType.moto,
        vehicleChosen: true,
        location: FakeLocationRepository(),
        routes: FakeRouteRepository(),
        createTrip: trips,
      );
      addTearDown(vm.dispose);
      vm.setComment('Portón azul');
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: (settings) {
            pushed.add('${settings.name} ${settings.arguments ?? ''}'.trim());
            return MaterialPageRoute<void>(
              builder: (_) => const Scaffold(body: Text('destino')),
            );
          },
          home: Scaffold(
            body: ChangeNotifierProvider.value(
              value: vm,
              child: ConfirmTripSubmitBar(onCreated: created.add),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Buscar conductor'));
      await tester.pumpAndSettle();
      expect(vm.comment, 'Portón azul');
      return (trips, created, pushed);
    }

    testWidgets('sin validar: diálogo y "Validar identidad" abre la '
        'validación, sin crear nada', (tester) async {
      final (_, created, pushed) = await montar(
        tester,
        const Result.ok(TripNeedsIdentity(IdentityState.unverified)),
      );
      expect(
        find.text('Valida tu identidad para pedir viajes'),
        findsOneWidget,
      );
      await tester.tap(find.text('Validar identidad'));
      await tester.pumpAndSettle();
      expect(created, isEmpty);
      expect(pushed, [RutasApp.validarIdentidad]);
    });

    testWidgets('bloqueada: "Escribir a soporte" abre el chat como cliente', (
      tester,
    ) async {
      final (_, created, pushed) = await montar(
        tester,
        const Result.ok(TripNeedsIdentity(IdentityState.blocked)),
      );
      await tester.tap(find.text('Escribir a soporte'));
      await tester.pumpAndSettle();
      expect(created, isEmpty);
      expect(pushed, ['${RutasApp.soporteChat} {userType: cliente}']);
    });

    testWidgets('"Ahora no" se queda en el detalle con lo elegido', (
      tester,
    ) async {
      final (trips, created, pushed) = await montar(
        tester,
        const Result.ok(TripNeedsIdentity(IdentityState.rejected)),
      );
      await tester.tap(find.text('Ahora no'));
      await tester.pumpAndSettle();
      expect(created, isEmpty);
      expect(pushed, isEmpty);
      expect(find.text('Buscar conductor'), findsOneWidget);
      expect(trips.drafts.single.vehicle, VehicleType.moto);
    });

    testWidgets('sin red: el aviso de hoy, sin diálogo de identidad', (
      tester,
    ) async {
      final (_, created, _) = await montar(
        tester,
        const Result.error(
          AppException(
            'No pudimos crear la solicitud. Revisa tu conexión e intenta de '
            'nuevo.',
          ),
        ),
      );
      expect(created, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('Revisa tu conexión'), findsOneWidget);
    });
  });
}
