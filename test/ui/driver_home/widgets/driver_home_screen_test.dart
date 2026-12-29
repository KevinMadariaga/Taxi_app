import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/ui/account/widgets/payment_accounts_screen.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/ui/account/widgets/account_screen.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_sheet.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_header.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_dialogs.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_idle_map.dart';
import 'package:taxi_app/ui/driver_home/widgets/request_preview_map.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';

import '../../../../testing/fakes/fake_ads_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_promotions_repository.dart';
import '../../../../testing/fakes/fake_app_info_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  Future<void> pumpHome(
    WidgetTester tester, {
    required FakeUserRepository users,
    FakeTripRequestRepository? trips,
    FakeLocationRepository? location,
    FakeDriverPresenceRepository? presence,
    String? unratedTripId,
    FakeSessionRepository? session,
    FakeDriverStatusRepository? status,
    FakeWalletRepository? wallet,
    FakeAdsRepository? ads,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(
            value: FakeAuthRepository(currentUserId: 'c1'),
          ),
          Provider<UserRepository>.value(value: users),
          Provider<TripRequestRepository>.value(
            value: trips ?? FakeTripRequestRepository(),
          ),
          Provider<DriverPresenceRepository>.value(
            value: presence ?? FakeDriverPresenceRepository(),
          ),
          Provider<DriverPauseRepository>.value(
            value: FakeDriverPauseRepository(),
          ),
          Provider<LocationRepository>.value(
            value: location ?? FakeLocationRepository(),
          ),
          Provider<RouteRepository>.value(value: FakeRouteRepository()),
          Provider<AdsRepository>.value(value: ads ?? FakeAdsRepository()),
          Provider<ExternalAppsRepository>.value(
            value: FakeExternalAppsRepository(),
          ),
          Provider<TripAlertsRepository>.value(
            value: FakeTripAlertsRepository(),
          ),
          Provider<PenaltyRepository>.value(
            value: FakePenaltyRepository(pending: true),
          ),
          Provider<SessionRepository>.value(
            value: session ?? FakeSessionRepository(),
          ),
          Provider<UpdateProfileUseCase>(
            create: (c) => UpdateProfileUseCase(
              auth: c.read(),
              users: c.read(),
              session: c.read(),
            ),
          ),
          Provider<SupportChatRepository>.value(
            value: FakeSupportChatRepository(),
          ),
          Provider<TripRepository>.value(
            value: FakeTripRepository()..unrated = unratedTripId,
          ),
          Provider<AppInfoRepository>.value(value: FakeAppInfoRepository()),
          // La pestaña Cuenta muestra el saldo; el inicio, si rige la
          // comisión.
          Provider<DriverStatusRepository>.value(
            // Validado: aceptar y ofertar llegan al servidor (002 RF-48).
            value:
                status ??
                FakeDriverStatusRepository(
                  status: const DriverStatus(
                    identity: IdentityState.verified,
                    isActivated: true,
                  ),
                ),
          ),
          Provider<WalletRepository>.value(
            value: wallet ?? FakeWalletRepository(),
          ),
          Provider<PromotionsRepository>.value(
            value: FakePromotionsRepository(),
          ),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => MaterialApp(
            home: const DriverHomeScreen(),
            onGenerateRoute: (settings) => MaterialPageRoute<void>(
              builder: (_) => Text('${settings.name} ${settings.arguments}'),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('sin calificar el último viaje, lo pide al abrir', (
    tester,
  ) async {
    final users = FakeUserRepository();
    await pumpHome(tester, users: users, unratedTripId: 'v9');
    await tester.pump();
    users.emitDriver(
      const DriverProfile(
        id: 'c1',
        name: 'Ana',
        isConnected: false,
        rating: 5,
        ratingCount: 1,
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    expect(find.text('No olvides calificar tu última carrera'), findsOneWidget);
    await tester.tap(find.text('Calificar ahora'));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.textContaining('/conductor/resumen'), findsOneWidget);
    expect(find.textContaining('v9, pendiente: true'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('sin medios de pago, el globo lleva a registrarlos', (
    tester,
  ) async {
    // El recorrido de la primera vez ya se vio: sale después de él.
    SharedPreferences.setMockInitialValues({
      'tour_visto_inicio_conductor_v1_c1': true,
    });
    final users = FakeUserRepository();
    final session = FakeSessionRepository();
    await pumpHome(tester, users: users, session: session);
    await tester.pump();
    users.emitDriver(const DriverProfile(id: 'c1', name: 'Ana'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    expect(session.paymentsHinted, {'c1'});
    expect(
      find.textContaining('Configura tus medios de pago', skipOffstage: false),
      findsOneWidget,
    );

    await tester.tap(find.textContaining('Configura tus medios de pago'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(PaymentAccountsScreen), findsOneWidget);
    expect(find.text('Datos de cobro'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('salen los anuncios para conductores, no los de clientes', (
    tester,
  ) async {
    Ad ad(String id, PromotionAudience audience) => Ad(
      id: id,
      imageUrl: 'https://x/$id.webp',
      createdAt: DateTime(2026),
      audience: audience,
    );
    await pumpHome(
      tester,
      users: FakeUserRepository(),
      ads: FakeAdsRepository(
        ads: [
          ad('a', PromotionAudience.drivers),
          ad('b', PromotionAudience.clients),
        ],
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    // Solo uno: el de conductores.
    expect(find.text('Publicidad'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conectar: espera el perfil y avisa si no se pudo', (
    tester,
  ) async {
    final users = FakeUserRepository()
      ..driverWriteResult = Result.error(Exception('unavailable'));

    await pumpHome(tester, users: users);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    DriverSheet sheet() => tester.widget(find.byType(DriverSheet));
    expect(sheet().isLoading, isTrue);
    // Tapado hasta saber si está conectado.
    expect(find.textContaining('Preparando'), findsOneWidget);

    users.emitDriver(
      const DriverProfile(
        id: 'c1',
        name: 'Ana',
        isConnected: false,
        rating: 5,
        ratingCount: 1,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Ana'), findsOneWidget);
    expect(sheet().isLoading, isFalse);

    // El botón cambia la carga por el texto con una transición.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    expect(find.textContaining('Preparando'), findsNothing);
    await tester.tap(find.text('Conectarme'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Revisa tu conexión'), findsOneWidget);

    // Las pestañas sin abrir no se montan: cada una lee Firestore.
    expect(find.byType(AccountScreen, skipOffstage: false), findsNothing);
    await tester.tap(find.text('Cuenta'));
    await tester.pump();
    expect(find.byType(AccountScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(DriverSheet), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('con la actualización obligatoria encima se desconecta', (
    tester,
  ) async {
    addTearDown(() => mandatoryUpdate.value = null);
    final users = FakeUserRepository();
    final presence = FakeDriverPresenceRepository();
    await pumpHome(
      tester,
      users: users,
      location: FakeLocationRepository(gps: const Coordinates(10, 10)),
      presence: presence,
    );
    await tester.pump();
    users.emitDriver(
      const DriverProfile(
        id: 'c1',
        name: 'Ana',
        isConnected: true,
        rating: 5,
        ratingCount: 1,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(presence.published, isNotEmpty);

    showMandatoryUpdate(
      const AppUpdate(
        installedVersion: '1.0.13',
        hasUpdate: true,
        isMandatory: true,
      ),
      onUpdate: () async => true,
    );
    await tester.pump();
    expect(presence.removals, 1);
    expect(users.driverCalls, ['desconectar']);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('minimizar deja de enviar la posición; volver la actualiza', (
    tester,
  ) async {
    void lifecycle(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);
    const here = Coordinates(10, 10);
    const far = Coordinates(10.01, 10);
    final users = FakeUserRepository();
    final presence = FakeDriverPresenceRepository();
    final location = FakeLocationRepository(gps: here);
    await pumpHome(
      tester,
      users: users,
      location: location,
      presence: presence,
    );
    await tester.pump();
    users.emitDriver(
      const DriverProfile(
        id: 'c1',
        name: 'Ana',
        isConnected: true,
        rating: 5,
        ratingCount: 1,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(presence.published, [here]);

    lifecycle([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]);
    location.gps = far;
    await tester.pump(const Duration(minutes: 10));
    expect(presence.published, [here]);

    lifecycle([
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(presence.published, [here, far]);
    expect(
      tester.widget<DriverIdleMap>(find.byType(DriverIdleMap)).position,
      far,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  group('al conectarse se explica la ubicación en segundo plano', () {
    Future<(FakeUserRepository, FakeLocationRepository)> open(
      WidgetTester tester, {
      required bool granted,
      bool connected = false,
    }) async {
      final users = FakeUserRepository();
      final location = FakeLocationRepository(gps: const Coordinates(10, 10))
        ..backgroundGranted = granted;
      await pumpHome(tester, users: users, location: location);
      await tester.pump();
      users.emitDriver(
        DriverProfile(
          id: 'c1',
          name: 'Ana',
          isConnected: connected,
          rating: 5,
          ratingCount: 1,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump(const Duration(milliseconds: 750));
      return (users, location);
    }

    Future<void> settle(WidgetTester tester) async {
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    void toggle(WidgetTester tester) => tester
        .widget<DriverSheet>(find.byType(DriverSheet))
        .onToggleConnection();

    final notice = find.text('Ubicación en segundo plano');

    testWidgets('primero el aviso; al activarla pide el permiso y se conecta', (
      tester,
    ) async {
      final (users, location) = await open(tester, granted: false);
      await tester.tap(find.text('Conectarme'));
      await settle(tester);
      expect(notice, findsOneWidget);
      expect(find.textContaining('app está cerrada'), findsOneWidget);
      // Nada antes de que responda.
      expect(location.backgroundGranted, isFalse);
      expect(users.driverCalls, isEmpty);

      await tester.tap(find.text('Activar ubicación'));
      await settle(tester);
      expect(location.backgroundGranted, isTrue);
      expect(users.driverCalls, ['conectar']);
    });

    testWidgets('"Recordar más tarde": no pide el permiso y se conecta', (
      tester,
    ) async {
      final (users, location) = await open(tester, granted: false);
      await tester.tap(find.text('Conectarme'));
      await settle(tester);
      await tester.tap(find.text('Recordar más tarde'));
      await settle(tester);
      expect(location.backgroundGranted, isFalse);
      expect(users.driverCalls, ['conectar']);

      // La próxima vez no se repite.
      toggle(tester);
      await settle(tester);
      expect(notice, findsNothing);
      expect(users.driverCalls, ['conectar', 'conectar']);
    });

    testWidgets('dos toques seguidos: conecta una sola vez', (tester) async {
      final (users, _) = await open(tester, granted: false);
      toggle(tester);
      toggle(tester);
      await settle(tester);
      expect(notice, findsOneWidget);
      expect(users.driverCalls, isEmpty);
      await tester.tap(find.text('Recordar más tarde'));
      await settle(tester);
      expect(users.driverCalls, ['conectar']);
    });

    testWidgets('había negado la ubicación: pide primero la normal', (
      tester,
    ) async {
      final (users, location) = await open(tester, granted: false);
      location.permissionGranted = false;
      await tester.tap(find.text('Conectarme'));
      await settle(tester);
      await tester.tap(find.text('Activar ubicación'));
      await settle(tester);
      expect(location.permissionGranted, isTrue);
      expect(location.backgroundGranted, isTrue);
      expect(users.driverCalls, ['conectar']);
    });

    testWidgets('con el permiso dado no sale', (tester) async {
      final (users, _) = await open(tester, granted: true);
      toggle(tester);
      await settle(tester);
      expect(notice, findsNothing);
      expect(users.driverCalls, ['conectar']);
    });

    testWidgets('al desconectarse no sale', (tester) async {
      final (users, _) = await open(tester, granted: false, connected: true);
      toggle(tester);
      await settle(tester);
      expect(notice, findsNothing);
      expect(users.driverCalls, ['desconectar']);
    });
  });

  testWidgets(
    'aceptar y un viaje asignado a la vez: una sola pregunta del permiso',
    (tester) async {
      final users = FakeUserRepository();
      final trips = FakeTripRequestRepository();
      await pumpHome(
        tester,
        users: users,
        trips: trips,
        location: FakeLocationRepository(gps: const Coordinates(10, 10))
          ..backgroundGranted = false,
      );
      await tester.pump();
      users.emitDriver(
        const DriverProfile(
          id: 'c1',
          name: 'Ana',
          isConnected: true,
          rating: 5,
          ratingCount: 1,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      trips.emitOpen(const [
        OpenTripRequest(
          id: 'a',
          clientId: 'cli',
          pickup: Coordinates(10.002, 10),
          pickupAddress: 'Parque Central',
          fare: 9000,
        ),
      ]);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 750));
      await tester.pump();
      await tester.tap(
        find.textContaining('Parque Central', findRichText: true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Aceptar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ubicación en segundo plano'), findsOneWidget);

      // El cliente le acepta una contraoferta anterior mientras pregunta.
      trips.emitAssigned('b');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Ubicación en segundo plano'), findsOneWidget);
    },
  );

  testWidgets('abrir y cerrar una solicitud no vuelve a cargar el inicio', (
    tester,
  ) async {
    final users = FakeUserRepository();
    final trips = FakeTripRequestRepository();
    await pumpHome(
      tester,
      users: users,
      trips: trips,
      location: FakeLocationRepository(gps: const Coordinates(10, 10)),
    );
    await tester.pump();
    users.emitDriver(
      const DriverProfile(
        id: 'c1',
        name: 'Ana',
        isConnected: true,
        rating: 5,
        ratingCount: 1,
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    // Conectado pero sin las solicitudes: sigue tapado, no "esperando".
    expect(find.textContaining('Preparando'), findsOneWidget);
    trips.emitOpen(const [
      OpenTripRequest(
        id: 'a',
        clientId: 'cli',
        pickup: Coordinates(10.002, 10),
        pickupAddress: 'Parque Central',
        fare: 9000,
      ),
    ]);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    expect(find.textContaining('Preparando'), findsNothing);
    expect(find.text('1 solicitud cerca'), findsOneWidget);

    final header = find.byType(DriverHeader, skipOffstage: false);
    final map = find.byType(DriverIdleMap, skipOffstage: false);
    final before = tester.element(header);
    final mapSize = tester.getSize(map);

    await tester.tap(find.textContaining('Parque Central', findRichText: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Aceptar'), findsOneWidget);
    expect(find.byType(DriverHeader), findsNothing);
    // Otro tamaño sería otra imagen del mapa.
    expect(tester.getSize(map), mapSize);

    // Ofertar: ni la hoja ni el teclado mueven lo que hay detrás.
    final openMap = find.byType(RequestPreviewMap);
    final accept = find.text('Aceptar');
    tester.view.viewPadding = const FakeViewPadding(bottom: 40);
    tester.view.padding = const FakeViewPadding(bottom: 40);
    await tester.pump();
    final openRect = tester.getRect(openMap);
    final acceptRect = tester.getRect(accept);
    await tester.tap(find.text('Ofertar'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    tester.view.padding = FakeViewPadding.zero;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.getRect(openMap), openRect);
    expect(tester.getRect(accept), acceptRect);
    expect(
      tester.getRect(find.text('Enviar contraoferta')).bottom,
      lessThan(844 - 340),
    );
    tester.view.resetViewInsets();
    Navigator.of(tester.element(find.byType(TextField))).pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    tester.view.resetViewPadding();
    tester.view.resetPadding();
    await tester.pump();

    await tester.tap(find.byTooltip('Volver'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DriverHeader), findsOneWidget);
    expect(tester.element(header), same(before));
    expect(tester.getSize(map), mapSize);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });

  group('comisión (spec 001)', () {
    final testers = CommissionProgram(startsAt: DateTime(2026, 12, 1));

    // El recorrido de la primera vez ya se vio.
    setUp(
      () => SharedPreferences.setMockInitialValues({
        'tour_visto_inicio_conductor_v1_c1': true,
      }),
    );

    Future<FakeTripRequestRepository> openRequest(
      WidgetTester tester, {
      required DriverStatus status,
    }) async {
      final users = FakeUserRepository();
      final trips = FakeTripRequestRepository();
      await pumpHome(
        tester,
        users: users,
        trips: trips,
        location: FakeLocationRepository(gps: const Coordinates(10, 10)),
        status: FakeDriverStatusRepository(status: status, program: testers),
      );
      await tester.pump();
      // Sin membresía: con la comisión ya no se pide.
      users.emitDriver(
        const DriverProfile(
          id: 'c1',
          name: 'Ana',
          vehiclePhotoUrl: 'https://v/f',
          vehicleModel: 'Spark',
          isConnected: true,
          rating: 5,
          ratingCount: 1,
          hasPaymentAccounts: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      trips.emitOpen(const [
        OpenTripRequest(
          id: 'a',
          clientId: 'cli',
          pickup: Coordinates(10.002, 10),
          pickupAddress: 'Parque Central',
          fare: 25000,
        ),
      ]);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.tap(
        find.textContaining('Parque Central', findRichText: true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return trips;
    }

    Future<void> tapAccept(WidgetTester tester) async {
      await tester.tap(find.text('Aceptar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> dispose(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('sin saldo: aviso fijo que no dice que dejará de recibir y '
        'lleva a Mis comisiones (RF-22)', (tester) async {
      final users = FakeUserRepository();
      final trips = FakeTripRequestRepository();
      final presence = FakeDriverPresenceRepository();
      await pumpHome(
        tester,
        users: users,
        trips: trips,
        presence: presence,
        location: FakeLocationRepository(gps: const Coordinates(10, 10)),
        status: FakeDriverStatusRepository(
          status: const DriverStatus(
            identity: IdentityState.verified,
            isActivated: true,
            balance: 1999,
            firstTripPending: false,
          ),
          program: testers,
        ),
      );
      await tester.pump();
      users.emitDriver(
        const DriverProfile(
          id: 'c1',
          name: 'Ana',
          isConnected: true,
          hasPaymentAccounts: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      trips.emitOpen(const []);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      // Sigue apareciendo en el mapa del cliente (RF-16).
      expect(presence.published, isNotEmpty);
      final banner = find.textContaining(
        'Abona a tus comisiones para aceptar nuevas solicitudes',
      );
      expect(banner, findsOneWidget);
      expect(find.textContaining('recibir'), findsNothing);
      expect(find.textContaining('membresía'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Abonar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('/conductor/saldo null'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('aceptar sin saldo: el mensaje con el monto y Abonar '
        '(RF-19, CA-12)', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 2000,
          firstTripPending: false,
        ),
      );
      trips.writeResult = const Result.error(
        InsufficientBalanceException(2500),
      );
      await tapAccept(tester);
      expect(trips.lastSeenFare, 25000);
      expect(
        find.text('Abona a tus comisiones para aceptar nuevas solicitudes'),
        findsOneWidget,
      );
      expect(find.textContaining(r'necesitas al menos $2.500'), findsOneWidget);
      await tester.tap(find.text('Abonar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('/conductor/saldo null'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('primera carrera: el aviso sale antes de aceptar (RF-58)', (
      tester,
    ) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
        ),
      );
      await tapAccept(tester);
      expect(
        find.textContaining('Por ser tu primera carrera no pagas comisión'),
        findsOneWidget,
      );
      expect(trips.calls, isNot(contains('conductorAcepta:a')));
      await tester.tap(find.text('Continuar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(trips.calls, contains('conductorAcepta:a'));
      await dispose(tester);
    });

    testWidgets('valor cambiado: no la toma y muestra el nuevo (RF-55)', (
      tester,
    ) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 10000,
          firstTripPending: false,
        ),
      );
      trips.writeResult = const Result.error(FareChangedException(28000));
      await tapAccept(tester);
      expect(find.textContaining(r'$28.000'), findsOneWidget);
      expect(find.text('Aceptar'), findsOneWidget);
      await dispose(tester);
    });
  });

  group('validar identidad (spec 002)', () {
    setUp(
      () => SharedPreferences.setMockInitialValues({
        'tour_visto_inicio_conductor_v1_c1': true,
      }),
    );

    Future<void> enter(
      WidgetTester tester, {
      required DriverStatus status,
      CommissionProgram? program,
      bool hasPaymentAccounts = true,
      String vehicleModel = 'Spark',
    }) async {
      final users = FakeUserRepository();
      await pumpHome(
        tester,
        users: users,
        location: FakeLocationRepository(gps: const Coordinates(10, 10)),
        status: FakeDriverStatusRepository(
          status: status,
          program:
              program ?? CommissionProgram(startsAt: DateTime(2026, 12, 1)),
        ),
      );
      await tester.pump();
      users.emitDriver(
        DriverProfile(
          id: 'c1',
          name: 'Ana',
          vehiclePhotoUrl: vehicleModel.isEmpty ? null : 'https://v/f',
          vehicleModel: vehicleModel,
          hasPaymentAccounts: hasPaymentAccounts,
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
    }

    Future<void> dispose(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    testWidgets('sin validar: la alerta y el aviso de saldo a la vez, y la '
        'alerta lleva a validar (RF-6)', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(balance: 0, firstTripPending: false),
      );
      expect(find.text('Validar identidad'), findsOneWidget);
      expect(
        find.textContaining(
          'Abona a tus comisiones para aceptar nuevas solicitudes',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Empezar'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.text('${RutasApp.validarIdentidad} null'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('validado no ve la alerta', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
        ),
      );
      expect(find.text('Validar identidad'), findsNothing);
      await dispose(tester);
    });

    testWidgets('en la fase previa también sale (002 RF-46)', (tester) async {
      await enter(
        tester,
        status: DriverStatus.empty,
        program: CommissionProgram.none,
      );
      expect(find.text('Valida tu identidad'), findsOneWidget);
      await dispose(tester);
    });
    testWidgets('aprobado sin tarjeta: el aviso no impide trabajar y lleva '
        'a la captura (004 RF-41)', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 10000,
          firstTripPending: false,
        ),
      );
      expect(find.text('Sube la tarjeta de propiedad'), findsOneWidget);
      expect(
        find.text(
          'Sube la tarjeta de propiedad de tu carro para seguir recibiendo '
          'solicitudes. Pronto será obligatoria.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Subir tarjeta'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(
        find.text('${RutasApp.tarjetaPropiedad} {tipo: carro}'),
        findsOneWidget,
      );
      await dispose(tester);
    });

    testWidgets('vehículo sin foto ni modelo: el aviso de la tarjeta lleva a '
        'Mis vehículos', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cards: {
            'carro': VehicleCard(
              type: 'carro',
              state: CardState.rejected,
              rejection: IdentityRejection(
                byPhotos: false,
                reason: 'No es ese carro',
              ),
            ),
          },
        ),
        vehicleModel: '',
      );
      await tester.tap(find.text('Subir de nuevo'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byType(VehiclesScreen), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('el globo de medios de pago sale pegado a la cara del '
        'conductor y el aviso de la tarjeta, debajo', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 10000,
          firstTripPending: false,
        ),
        hasPaymentAccounts: false,
      );
      final balloon = find.textContaining('Configura tus medios de pago');
      final card = find.text('Sube la tarjeta de propiedad');
      expect(balloon, findsOneWidget);
      expect(card, findsOneWidget);
      expect(
        tester.getBottomLeft(balloon).dy,
        lessThan(tester.getTopLeft(card).dy),
      );
      expect(tester.takeException(), isNull);
      await dispose(tester);
    });

    testWidgets('con la tarjeta aprobada no hay aviso', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cardInUse: true,
        ),
      );
      expect(find.textContaining('tarjeta'), findsNothing);
      expect(find.textContaining('registro'), findsNothing);
      await dispose(tester);
    });

    testWidgets('tarjeta en revisión con la exigencia: sin botón', (
      tester,
    ) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cards: {
            'carro': VehicleCard(type: 'carro', state: CardState.inReview),
          },
        ),
        program: const CommissionProgram(requiresCard: true),
      );
      expect(find.text('Tarjeta en revisión'), findsOneWidget);
      expect(
        find.text(
          'Podrás aceptar solicitudes con este vehículo cuando un '
          'administrador la apruebe.',
        ),
        findsOneWidget,
      );
      expect(find.text('Subir tarjeta'), findsNothing);
      await dispose(tester);
    });

    for (final (registration, title) in const [
      (null, 'Envía tu registro de conductor'),
      (
        DriverRegistration(pending: true),
        'Tu registro de conductor está en revisión',
      ),
      (
        DriverRegistration(
          rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
        ),
        'Revisa tu registro de conductor',
      ),
    ]) {
      testWidgets('validado sin aprobación: "$title" (004 RF-25)', (
        tester,
      ) async {
        await enter(
          tester,
          status: DriverStatus(
            identity: IdentityState.verified,
            registration: registration,
          ),
        );
        expect(find.text(title), findsOneWidget);
        expect(find.text('Sube la tarjeta de propiedad'), findsNothing);
        expect(tester.takeException(), isNull);
        await dispose(tester);
      });
    }

    testWidgets('validado como cliente: sin validar identidad, ni al cargar; '
        'solo "Envía tu registro de conductor" (004 RF-31, CA-17)', (
      tester,
    ) async {
      final users = FakeUserRepository();
      await pumpHome(
        tester,
        users: users,
        location: FakeLocationRepository(gps: const Coordinates(10, 10)),
        status: FakeDriverStatusRepository(
          status: const DriverStatus(
            identity: IdentityState.verified,
            accountRole: AccountRole.client,
          ),
        ),
      );
      void expectNoIdentityPrompt() {
        expect(find.text('Valida tu identidad'), findsNothing);
        expect(find.text('Validar identidad'), findsNothing);
        expect(
          find.text('Valida tu identidad para aceptar solicitudes'),
          findsNothing,
        );
      }

      expectNoIdentityPrompt();
      await tester.pump();
      expectNoIdentityPrompt();
      users.emitDriver(const DriverProfile(id: 'c1', name: 'Ana'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
        expectNoIdentityPrompt();
      }
      expect(find.text('Envía tu registro de conductor'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await dispose(tester);
    });

    testWidgets('rechazado y después la identidad bloqueada: sin "Corregir '
        'registro" (respuesta 30)', (tester) async {
      await enter(
        tester,
        status: const DriverStatus(
          identity: IdentityState.blocked,
          registration: DriverRegistration(
            rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
          ),
        ),
      );
      expect(find.text('Revisa tu registro de conductor'), findsNothing);
      expect(find.text('Corregir registro'), findsNothing);
      expect(tester.takeException(), isNull);
      await dispose(tester);
    });
  });

  group('aceptar sin la identidad validada (002 RF-48)', () {
    setUp(
      () => SharedPreferences.setMockInitialValues({
        'tour_visto_inicio_conductor_v1_c1': true,
      }),
    );

    Future<FakeTripRequestRepository> openRequest(
      WidgetTester tester, {
      required DriverStatus status,
      CommissionProgram program = CommissionProgram.none,
    }) async {
      final users = FakeUserRepository();
      final trips = FakeTripRequestRepository();
      await pumpHome(
        tester,
        users: users,
        trips: trips,
        location: FakeLocationRepository(gps: const Coordinates(10, 10)),
        status: FakeDriverStatusRepository(status: status, program: program),
      );
      await tester.pump();
      users.emitDriver(
        const DriverProfile(
          id: 'c1',
          name: 'Ana',
          vehiclePhotoUrl: 'https://v/f',
          vehicleModel: 'Spark',
          isConnected: true,
          rating: 5,
          ratingCount: 1,
          hasPaymentAccounts: true,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      trips.emitOpen(const [
        OpenTripRequest(
          id: 'a',
          clientId: 'cli',
          pickup: Coordinates(10.002, 10),
          pickupAddress: 'Parque Central',
          fare: 25000,
        ),
      ]);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await tester.tap(
        find.textContaining('Parque Central', findRichText: true),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      return trips;
    }

    Future<void> tapAndSettle(WidgetTester tester, Finder target) async {
      await tester.tap(target);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 300));
      }
    }

    Future<void> dispose(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    }

    Iterable<String> serverCalls(FakeTripRequestRepository trips) =>
        trips.calls.where((c) => !c.startsWith('visto'));

    final cases = {
      IdentityState.unverified: (
        title: 'Valida tu identidad para aceptar solicitudes',
        message:
            'Un administrador debe comprobar que eres la persona de tu foto '
            'de perfil. Las solicitudes te siguen llegando.',
        cancel: 'Ahora no',
        action: 'Validar identidad',
        route: '${RutasApp.validarIdentidad} null',
      ),
      IdentityState.rejected: (
        title: 'Corrige tu validación para aceptar solicitudes',
        message:
            'Un administrador revisó tus fotos y hay algo por corregir. Mira '
            'el motivo y envíalas de nuevo. Las solicitudes te siguen '
            'llegando.',
        cancel: 'Ahora no',
        action: 'Corregir',
        route: '${RutasApp.validarIdentidad} null',
      ),
      IdentityState.inReview: (
        title: 'Tus fotos están en revisión',
        message:
            'Podrás aceptar solicitudes cuando un administrador las apruebe. '
            'Te avisaremos cuando termine; mientras tanto te siguen llegando.',
        cancel: 'Entendido',
        action: 'Ver estado',
        route: '${RutasApp.validarIdentidad} null',
      ),
      IdentityState.blocked: (
        title: 'Tu validación está bloqueada',
        message:
            'Usaste los 3 intentos. Escríbenos por el chat de soporte para '
            'continuar. Las solicitudes te siguen llegando, pero no puedes '
            'aceptarlas.',
        cancel: 'Ahora no',
        action: 'Escribir a soporte',
        route: '${RutasApp.soporteChat} {userType: conductor}',
      ),
    };

    for (final MapEntry(key: state, value: texts) in cases.entries) {
      testWidgets('${state.name}: Aceptar y Ofertar muestran su diálogo, sin '
          'llamar al servidor', (tester) async {
        final trips = await openRequest(
          tester,
          status: DriverStatus(identity: state),
        );
        for (final button in ['Aceptar', 'Ofertar']) {
          await tapAndSettle(tester, find.text(button));
          expect(find.text(texts.title), findsOneWidget);
          expect(find.text(texts.message), findsOneWidget);
          // Secundario a la izquierda, principal a la derecha.
          expect(
            tester.getCenter(find.text(texts.cancel)).dx,
            lessThan(tester.getCenter(find.text(texts.action)).dx),
          );
          expect(find.textContaining('comisión'), findsNothing);
          expect(find.textContaining('saldo'), findsNothing);
          expect(find.textContaining('membresía'), findsNothing);
          await tapAndSettle(tester, find.text(texts.cancel));
          expect(find.text(texts.title), findsNothing);
          // La solicitud sigue en pantalla y no se abrió la hoja.
          expect(find.text('Aceptar'), findsOneWidget);
          expect(find.text('Enviar contraoferta'), findsNothing);
        }
        expect(serverCalls(trips), isEmpty);

        await tapAndSettle(tester, find.text('Aceptar'));
        await tapAndSettle(tester, find.text(texts.action));
        expect(find.text(texts.route), findsOneWidget);
        await dispose(tester);
      });
    }

    testWidgets('validado con el registro en revisión: lo explica, sin pedir '
        'validar otra vez ni llamar al servidor', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          registration: DriverRegistration(pending: true),
        ),
      );
      for (final button in ['Aceptar', 'Ofertar']) {
        await tapAndSettle(tester, find.text(button));
        expect(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Tu registro de conductor está en revisión'),
          ),
          findsOneWidget,
        );
        expect(
          find.text('Valida tu identidad para aceptar solicitudes'),
          findsNothing,
        );
        await tapAndSettle(tester, find.text('Entendido'));
      }
      expect(serverCalls(trips), isEmpty);
      await dispose(tester);
    });

    testWidgets('el servidor rechaza con el estado: su diálogo, con los '
        'textos desde la entrada en vigor (CA-32)', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 10000,
          firstTripPending: false,
        ),
        program: CommissionProgram(startsAt: DateTime(2026, 12, 1)),
      );
      trips.writeResult = const Result.error(
        IdentityRequiredException(IdentityState.unverified),
      );
      await tapAndSettle(tester, find.text('Aceptar'));
      expect(serverCalls(trips), ['conductorAcepta:a']);
      expect(
        find.text(
          'Un administrador debe comprobar que eres la persona de tu foto de '
          'perfil. Hasta que la apruebe no te llegarán solicitudes nuevas.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('te siguen llegando'), findsNothing);
      await dispose(tester);
    });

    testWidgets('el servidor rechaza la contraoferta por la identidad: la '
        'hoja se cierra y sale su diálogo', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
        ),
      );
      await tapAndSettle(tester, find.text('Ofertar'));
      expect(find.text('Enviar contraoferta'), findsOneWidget);
      trips.writeResult = const Result.error(
        IdentityRequiredException(IdentityState.inReview),
      );
      await tapAndSettle(tester, find.text('Enviar contraoferta'));
      expect(serverCalls(trips), contains(startsWith('contraoferta:a')));
      expect(find.text('Enviar contraoferta'), findsNothing);
      expect(find.text('Tus fotos están en revisión'), findsOneWidget);
      await tapAndSettle(tester, find.text('Entendido'));
      expect(find.text('Aceptar'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('el servidor rechaza sin el estado: el genérico', (
      tester,
    ) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
        ),
      );
      trips.writeResult = const Result.error(IdentityRequiredException(null));
      await tapAndSettle(tester, find.text('Aceptar'));
      expect(
        find.text('Valida tu identidad para aceptar solicitudes'),
        findsOneWidget,
      );
      expect(
        find.text('Revisa el estado de tu validación para continuar.'),
        findsOneWidget,
      );
      await tapAndSettle(tester, find.text('Ahora no'));
      expect(find.text('Aceptar'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('el servidor rechaza por la tarjeta: "Sube la tarjeta…" y '
        'lleva a la captura (004 D-21)', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cardInUse: true,
        ),
      );
      trips.writeResult = const Result.error(CardRequiredException());
      await tapAndSettle(tester, find.text('Aceptar'));
      expect(serverCalls(trips), ['conductorAcepta:a']);
      expect(find.text('Sube la tarjeta de propiedad'), findsOneWidget);
      expect(
        find.text(
          'Sube la tarjeta de propiedad de tu carro para aceptar solicitudes.',
        ),
        findsOneWidget,
      );
      await tapAndSettle(tester, find.text('Subir tarjeta'));
      expect(
        find.text('${RutasApp.tarjetaPropiedad} {tipo: carro}'),
        findsOneWidget,
      );
      await dispose(tester);
    });

    testWidgets('el servidor rechaza la contraoferta por la tarjeta: la hoja '
        'se cierra y sale su diálogo', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cardInUse: true,
        ),
      );
      await tapAndSettle(tester, find.text('Ofertar'));
      trips.writeResult = const Result.error(CardRequiredException());
      await tapAndSettle(tester, find.text('Enviar contraoferta'));
      expect(find.text('Enviar contraoferta'), findsNothing);
      expect(find.text('Sube la tarjeta de propiedad'), findsOneWidget);
      await tapAndSettle(tester, find.text('Ahora no'));
      expect(find.text('Aceptar'), findsOneWidget);
      await dispose(tester);
    });

    testWidgets('con la exigencia y la tarjeta por corregir: su diálogo sin '
        'llamar al servidor', (tester) async {
      final trips = await openRequest(
        tester,
        status: const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          cards: {
            'carro': VehicleCard(
              type: 'carro',
              state: CardState.rejected,
              rejection: IdentityRejection(
                byPhotos: false,
                reason: 'No se lee',
              ),
            ),
          },
        ),
        program: const CommissionProgram(requiresCard: true),
      );
      for (final button in ['Aceptar', 'Ofertar']) {
        await tapAndSettle(tester, find.text(button));
        expect(find.text('Revisa tu tarjeta de propiedad'), findsWidgets);
        expect(
          find.text(
            'Un administrador encontró algo por corregir: No se lee. Toma '
            'las fotos de nuevo.',
          ),
          findsWidgets,
        );
        await tapAndSettle(tester, find.text('Ahora no'));
        expect(find.text('Enviar contraoferta'), findsNothing);
      }
      expect(serverCalls(trips), isEmpty);
      await dispose(tester);
    });

    for (final (size, scale, dark) in [
      (const Size(320, 568), 1.6, false),
      (const Size(320, 568), 1.6, true),
      (const Size(1024, 1366), 1.0, true),
    ]) {
      testWidgets('el diálogo cabe en $size con letra $scale '
          '(${dark ? 'oscuro' : 'claro'})', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ScreenUtilInit(
            designSize: const Size(390, 844),
            builder: (_, _) => MaterialApp(
              theme: AppThemeConfig.lightTheme,
              darkTheme: AppThemeConfig.darkTheme,
              themeMode: dark ? ThemeMode.dark : ThemeMode.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showIdentityRequired(
                    context,
                    state: IdentityState.blocked,
                    commissionMode: false,
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('abrir'));
        await tester.pumpAndSettle();
        expect(find.text('Tu validación está bloqueada'), findsOneWidget);
        expect(find.text('Escribir a soporte'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
