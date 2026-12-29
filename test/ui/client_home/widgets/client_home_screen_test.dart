import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/ui/account/widgets/identity_card.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/client_home/widgets/destination_search_box.dart';
import 'package:taxi_app/ui/client_home/widgets/home_header.dart';
import 'package:taxi_app/ui/core/widgets/hint_balloon.dart';

import '../../../../testing/fakes/fake_promotions_repository.dart';
import '../../../../testing/fakes/fake_ads_repository.dart';
import '../../../../testing/fakes/fake_app_info_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_identity_repository.dart';
import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_place_search_repository.dart';
import '../../../../testing/fakes/fake_recent_places_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

// El tema usa `.sp`: se construye dentro de ScreenUtilInit.
Widget _app(
  ThemeData Function() theme, {
  required FakeSessionRepository session,
  List<FavoritePlace> favorites = const [],
  List<RecentPlace> recent = const [],
  FakeLocationRepository? location,
  DriverStatus identity = DriverStatus.empty,
}) {
  return MultiProvider(
    providers: [
      Provider<AuthRepository>.value(
        value: FakeAuthRepository(currentUserId: 'u1'),
      ),
      Provider<UserRepository>.value(
        value: FakeUserRepository(user: fakeAppUser(firstName: 'ANA maría')),
      ),
      Provider<SessionRepository>.value(value: session),
      Provider<DriverStatusRepository>.value(
        value: FakeDriverStatusRepository(status: identity),
      ),
      Provider<IdentityRepository>.value(value: FakeIdentityRepository()),
      Provider<SupportChatRepository>.value(value: FakeSupportChatRepository()),
      Provider<TripRepository>.value(value: FakeTripRepository()),
      Provider<TripRequestRepository>.value(value: FakeTripRequestRepository()),
      Provider<AppInfoRepository>.value(value: FakeAppInfoRepository()),
      Provider<PromotionsRepository>.value(value: FakePromotionsRepository()),
      Provider<AdsRepository>.value(value: FakeAdsRepository()),
      Provider<LocationRepository>.value(
        value:
            location ??
            FakeLocationRepository(gps: const Coordinates(8.24, -73.35)),
      ),
      Provider<FavoritePlacesRepository>.value(
        value: FakeFavoritePlacesRepository(places: List.of(favorites)),
      ),
      Provider<PlaceSearchRepository>.value(value: FakePlaceSearchRepository()),
      Provider<RecentPlacesRepository>.value(
        value: FakeRecentPlacesRepository(places: List.of(recent)),
      ),
      Provider<ExternalAppsRepository>.value(
        value: FakeExternalAppsRepository(),
      ),
    ],
    child: ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: theme(),
        home: const ClientHomeScreen(authUid: 'u1'),
      ),
    ),
  );
}

/// El inicio tiene animaciones que se repiten (flecha de búsqueda): se
/// avanza el reloj en vez de esperar a que todo se detenga.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUpAll(setupFirebaseForTests);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (name, theme) in [
    ('claro', () => AppThemeConfig.lightTheme),
    ('oscuro', () => AppThemeConfig.darkTheme),
  ]) {
    for (final size in [
      const Size(360, 640),
      const Size(430, 932),
      const Size(800, 1280),
    ]) {
      testWidgets('modo $name ${size.width.toInt()}px: sin desbordes', (
        tester,
      ) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Ya vio la bienvenida: se prueba la pantalla, no el diálogo.
        final session = FakeSessionRepository()..welcomed.add('u1');
        await tester.pumpWidget(
          _app(
            theme,
            session: session,
            favorites: const [
              FavoritePlace(
                id: 'f1',
                name: 'Casa',
                address: 'Cra 7',
                position: Coordinates(8.25, -73.35),
              ),
            ],
            recent: const [
              RecentPlace(
                name: 'Universidad Francisco de Paula Santander Ocaña',
                address: 'Vía Acolsure, Ocaña, Norte de Santander',
                position: Coordinates(8.24, -73.32),
              ),
            ],
          ),
        );
        await _settle(tester);

        expect(find.text('Hola, Ana'), findsOneWidget);
        expect(find.text('¿A dónde vamos?'), findsOneWidget);
        expect(find.text('Ubicaciones favoritas'), findsOneWidget);
        expect(find.text('Casa'), findsOneWidget);
        // El inicio ya no muestra el último destino.
        expect(
          find.text('Universidad Francisco de Paula Santander Ocaña'),
          findsNothing,
        );
        expect(find.text('Calle 1'), findsOneWidget);
        if (size.width >= 800) {
          // Tablet: contenido centrado con ancho máximo, no estirado.
          final box = tester.getRect(find.text('¿A dónde vamos?'));
          expect(box.left, greaterThan(80));
        }
        // Sin mapa; la promoción y "Elige tu vehículo" van más abajo.
        // La primera Scrollable es la lista del inicio (las otras van dentro).
        await tester.scrollUntilVisible(
          find.text('Elige tu vehículo'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('¿Quieres promocionar tu negocio?'), findsOneWidget);
        expect(find.byType(Image), findsAtLeastNWidgets(2));
        for (final tab in ['Inicio', 'Servicios', 'Actividad', 'Cuenta']) {
          expect(find.text(tab), findsOneWidget);
        }
        expect(tester.takeException(), isNull);

        // Pestaña Servicios.
        await tester.tap(find.text('Servicios'));
        await _settle(tester);
        expect(
          find.text('Elige cómo quieres moverte por Ocaña.'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('sin favoritos no muestra sección ni sugerencias', (
    tester,
  ) async {
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);

    expect(find.text('Ubicaciones favoritas'), findsNothing);
    expect(find.textContaining('Sugerencias'), findsNothing);
    expect(find.text('Trabajo'), findsNothing);
  });

  for (final (size, scale, dark) in [
    (const Size(320, 568), 1.6, false),
    (const Size(390, 844), 1.0, true),
    (const Size(800, 1280), 1.0, false),
  ]) {
    testWidgets('sin validar ${size.width.toInt()}px: la primera vez sale el '
        'globo y lleva al cuadro de Cuenta', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      ThemeData theme() =>
          dark ? AppThemeConfig.darkTheme : AppThemeConfig.lightTheme;
      final session = FakeSessionRepository()..welcomed.add('u1');
      await tester.pumpWidget(_app(theme, session: session));
      await _settle(tester);
      final hint = find.textContaining('Valida tu identidad');
      expect(hint, findsOneWidget);
      expect(tester.takeException(), isNull);
      // Encima de la barra, sin taparla.
      expect(
        tester.getRect(find.byType(HintBalloon)).bottom,
        lessThan(tester.getRect(find.text('Cuenta')).top),
      );

      await tester.tap(hint);
      await _settle(tester);
      expect(hint, findsNothing);
      expect(find.byType(IdentityCard).hitTestable(), findsOneWidget);

      // La segunda vez ya no sale.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(_app(theme, session: session));
      await _settle(tester);
      expect(hint, findsNothing);
    });
  }

  testWidgets('por corregir: la nota va bajo la búsqueda (RF-37)', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        () => AppThemeConfig.lightTheme,
        session: FakeSessionRepository()..welcomed.add('u1'),
        identity: const DriverStatus(identity: IdentityState.rejected),
      ),
    );
    await _settle(tester);
    expect(
      tester.getTopLeft(find.text('Corrige tu validación')).dy,
      greaterThan(tester.getBottomLeft(find.byType(DestinationSearchBox)).dy),
    );
    expect(find.byType(HintBalloon), findsNothing);
  });

  testWidgets('la barra flota: el contenido sigue por detrás', (tester) async {
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.extendBody, isTrue);
    await tester.scrollUntilVisible(
      find.text('Carro'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Carro'), findsOneWidget);
    expect(find.text('Moto'), findsOneWidget);
  });

  for (final size in [const Size(360, 640), const Size(800, 1280)]) {
    testWidgets(
      'bienvenida ${size.width.toInt()}px: "No, gracias" cierra sin recorrido',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _app(
            () => AppThemeConfig.lightTheme,
            session: FakeSessionRepository(),
          ),
        );
        await _settle(tester);

        expect(find.text('Te damos la bienvenida a Ride'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('No, gracias'));
        await _settle(tester);
        expect(find.text('Te damos la bienvenida a Ride'), findsNothing);
        expect(find.text('Tu ubicación'), findsNothing);
      },
    );
  }

  testWidgets('"Sí, necesito ayuda" abre el recorrido de la pantalla', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: FakeSessionRepository()),
    );
    await _settle(tester);

    await tester.tap(find.text('Sí, necesito ayuda'));
    await _settle(tester);
    expect(find.text('Te damos la bienvenida a Ride'), findsNothing);
    expect(find.text('Tu ubicación'), findsOneWidget);
  });

  testWidgets('barra de estado del color de fondo, sin hueco arriba', (
    tester,
  ) async {
    // Pantalla alta: el contenido no la llena y antes quedaba centrado en
    // vertical, con un hueco bajo la barra de estado.
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);

    final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(region.value.statusBarColor, isNot(AppColores.primary));
    // Sin AppBar y con la campana compacta, el encabezado arranca arriba.
    expect(find.byType(AppBar), findsNothing);
    expect(tester.getTopLeft(find.text('Calle 1')).dy, lessThan(24));
  });

  testWidgets('el GPS se pide otra vez solo al volver de segundo plano', (
    tester,
  ) async {
    final location = FakeLocationRepository(
      gps: const Coordinates(8.24, -73.35),
    );
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(
        () => AppThemeConfig.lightTheme,
        session: session,
        location: location,
      ),
    );
    await _settle(tester);
    final initial = location.gpsRequests;

    // Diálogo del sistema o cambio de foco: inactive → resumed.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _settle(tester);
    expect(location.gpsRequests, initial);

    // Segundo plano de verdad: sí vuelve a pedirlo.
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
    await _settle(tester);
    expect(location.gpsRequests, initial + 1);
  });

  testWidgets('tocar la dirección abre la pantalla de recogida', (
    tester,
  ) async {
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);
    await tester.tap(find.text('Calle 1'));
    await _settle(tester);
    expect(find.text('¿Dónde te recogemos?'), findsOneWidget);
  });

  for (final (width, dark) in [(360.0, false), (800.0, true)]) {
    testWidgets('globo de la recogida ${width.toInt()}px: sale bajo la '
        'dirección larga acortada y se cierra', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = FakeSessionRepository()
        ..welcomed.add('u1')
        ..pickupHintDue = true;
      const long =
          'Universidad Francisco de Paula Santander Ocaña sede El Algodonal';
      await tester.pumpWidget(
        _app(
          () => dark ? AppThemeConfig.darkTheme : AppThemeConfig.lightTheme,
          session: session,
          location: FakeLocationRepository(
            gps: const Coordinates(8.24, -73.35),
            address: '$long, Vía Acolsure',
          ),
        ),
      );
      await _settle(tester);

      final balloon = find.textContaining('Te recogeremos aquí');
      expect(balloon, findsOneWidget);
      final address = tester.getRect(find.text(long));
      expect(address.right, lessThan(width - 40));
      expect(tester.getRect(balloon).top, greaterThan(address.bottom));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('Cerrar'));
      await tester.pump();
      expect(balloon, findsNothing);
    });
  }

  testWidgets('el globo se va solo y no sale si ya salió hoy', (tester) async {
    final session = FakeSessionRepository()
      ..welcomed.add('u1')
      ..pickupHintDue = true;
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);
    final balloon = find.textContaining('Te recogeremos aquí');
    expect(balloon, findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    expect(balloon, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);
    expect(balloon, findsNothing);
  });

  group(
    'globo de identidad después del globo de la recogida (RF-37, CA-32)',
    () {
      final note = find.textContaining('Valida tu identidad');
      final balloon = find.textContaining('Te recogeremos aquí');

      testWidgets('con globo: sin nota hasta cerrarlo con la X', (
        tester,
      ) async {
        final session = FakeSessionRepository()
          ..welcomed.add('u1')
          ..pickupHintDue = true;
        await tester.pumpWidget(
          _app(() => AppThemeConfig.lightTheme, session: session),
        );
        await _settle(tester);
        expect(balloon, findsOneWidget);
        expect(note, findsNothing);

        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        expect(balloon, findsNothing);
        expect(note, findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('con globo: la nota sale cuando el globo se va solo', (
        tester,
      ) async {
        final session = FakeSessionRepository()
          ..welcomed.add('u1')
          ..pickupHintDue = true;
        await tester.pumpWidget(
          _app(() => AppThemeConfig.lightTheme, session: session),
        );
        await _settle(tester);
        expect(note, findsNothing);
        await tester.pump(const Duration(seconds: 9));
        expect(balloon, findsNothing);
        expect(note, findsOneWidget);
      });

      testWidgets('con la bienvenida abierta no hay nota; tras cerrarla, sí', (
        tester,
      ) async {
        await tester.pumpWidget(
          _app(
            () => AppThemeConfig.lightTheme,
            session: FakeSessionRepository(),
          ),
        );
        await _settle(tester);
        expect(find.text('Te damos la bienvenida a Ride'), findsOneWidget);
        expect(note, findsNothing);

        await tester.tap(find.text('No, gracias'));
        await _settle(tester);
        expect(note, findsOneWidget);
      });

      testWidgets('dirección tardía: la nota se oculta con el globo y vuelve', (
        tester,
      ) async {
        final location = _LateAddressLocation();
        final session = FakeSessionRepository()
          ..welcomed.add('u1')
          ..pickupHintDue = true;
        await tester.pumpWidget(
          _app(
            () => AppThemeConfig.lightTheme,
            session: session,
            location: location,
          ),
        );
        await _settle(tester);
        expect(balloon, findsNothing);
        expect(note, findsOneWidget);

        location.late.complete('Calle 1');
        await _settle(tester);
        expect(balloon, findsOneWidget);
        expect(note, findsNothing);

        await tester.tap(find.byTooltip('Cerrar'));
        await tester.pump();
        expect(note, findsOneWidget);
      });

      testWidgets('validada: el globo sale igual y no hay nota', (
        tester,
      ) async {
        final session = FakeSessionRepository()
          ..welcomed.add('u1')
          ..pickupHintDue = true;
        await tester.pumpWidget(
          _app(
            () => AppThemeConfig.lightTheme,
            session: session,
            identity: const DriverStatus(identity: IdentityState.verified),
          ),
        );
        await _settle(tester);
        expect(balloon, findsOneWidget);
        expect(note, findsNothing);
        await tester.pump(const Duration(seconds: 9));
        expect(balloon, findsNothing);
        expect(note, findsNothing);
      });
    },
  );

  test('dirección corta: solo la calle o el lugar', () {
    expect(
      HomeHeader.shortAddress('Calle 11 # 12-30, Centro, Ocaña'),
      'Calle 11 # 12-30',
    );
    expect(HomeHeader.shortAddress('12-30, Calle 11'), 'Calle 11');
    expect(
      HomeHeader.shortAddress('Calle 11, Calle 11 #12-30'),
      'Calle 11 #12-30',
    );
    expect(HomeHeader.shortAddress(textoSinDireccion), isNull);
    expect(HomeHeader.shortAddress(null), isNull);
  });

  testWidgets('sin primera vez no sale bienvenida ni recorrido', (
    tester,
  ) async {
    final session = FakeSessionRepository()..welcomed.add('u1');
    await tester.pumpWidget(
      _app(() => AppThemeConfig.lightTheme, session: session),
    );
    await _settle(tester);
    expect(find.text('Te damos la bienvenida a Ride'), findsNothing);
    expect(find.text('Tu ubicación'), findsNothing);
  });

  testWidgets('primera vez con el GPS apagado: un diálogo y después el otro', (
    tester,
  ) async {
    final location = FakeLocationRepository(
      gps: const Coordinates(8.24, -73.35),
    )..serviceEnabled = false;
    await tester.pumpWidget(
      _app(
        () => AppThemeConfig.lightTheme,
        session: FakeSessionRepository(),
        location: location,
      ),
    );
    await _settle(tester);
    expect(find.text('GPS desactivado'), findsOneWidget);
    expect(find.text('Te damos la bienvenida a Ride'), findsNothing);

    await tester.tap(find.text('Cancelar'));
    await _settle(tester);
    expect(find.text('GPS desactivado'), findsNothing);
    expect(find.text('Te damos la bienvenida a Ride'), findsOneWidget);
  });
}

/// La dirección de la recogida llega cuando la prueba quiera.
class _LateAddressLocation extends FakeLocationRepository {
  _LateAddressLocation() : super(gps: const Coordinates(8.24, -73.35));

  final late = Completer<String>();

  @override
  Future<String> addressFor(Coordinates position) => late.future;
}
