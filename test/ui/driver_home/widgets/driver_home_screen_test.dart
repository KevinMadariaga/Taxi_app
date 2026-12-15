import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/ui/driver_home/widgets/connect_button.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  testWidgets('conectar: espera el perfil y avisa si no se pudo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final users = FakeUserRepository()
      ..driverWriteResult = Result.error(Exception('unavailable'));

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AuthRepository>.value(
            value: FakeAuthRepository(currentUserId: 'c1'),
          ),
          Provider<UserRepository>.value(value: users),
          Provider<TripRequestRepository>.value(
            value: FakeTripRequestRepository(),
          ),
          Provider<DriverPresenceRepository>.value(
            value: FakeDriverPresenceRepository(),
          ),
          Provider<LocationRepository>.value(value: FakeLocationRepository()),
          Provider<RouteRepository>.value(value: FakeRouteRepository()),
          Provider<TripAlertsRepository>.value(
            value: FakeTripAlertsRepository(),
          ),
          Provider<SessionRepository>.value(value: FakeSessionRepository()),
        ],
        child: ScreenUtilInit(
          designSize: const Size(390, 844),
          builder: (_, _) => const MaterialApp(home: DriverHomeScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    ConnectButton button() => tester.widget(find.byType(ConnectButton));
    expect(button().isLoading, isTrue);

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
    expect(find.text('ANA'), findsOneWidget);
    expect(button().isLoading, isFalse);

    await tester.tap(find.text('Desconectado'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Revisa tu conexión'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
