import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/use_cases/update_profile_use_case.dart';
import 'package:taxi_app/ui/account/widgets/edit_profile_screen.dart';
import 'package:taxi_app/data/repositories/app_info/app_info_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/ui/account/widgets/account_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_sheet.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_header.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_idle_map.dart';
import 'package:taxi_app/ui/driver_home/widgets/request_preview_map.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_promotions_repository.dart';
import '../../../../testing/fakes/fake_app_info_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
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
        membershipActive: true,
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
    users.emitDriver(
      const DriverProfile(id: 'c1', name: 'Ana', membershipActive: true),
    );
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
    expect(find.byType(EditProfileScreen), findsOneWidget);
    expect(find.text('DATOS DE COBRO'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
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
        membershipActive: true,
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
        membershipActive: true,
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
          membershipActive: true,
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
        membershipActive: true,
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
}
