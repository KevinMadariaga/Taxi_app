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
import 'package:taxi_app/screens/perfil/perfil.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_sheet.dart';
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

    DriverSheet sheet() => tester.widget(find.byType(DriverSheet));
    expect(sheet().isLoading, isTrue);
    // Un solo aviso de carga, y el resto de la pantalla ya visible.
    expect(find.text('Buscando tu ubicación...'), findsOneWidget);
    expect(find.textContaining('Preparando'), findsNothing);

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
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Conectarme'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Revisa tu conexión'), findsOneWidget);

    // Las pestañas sin abrir no se montan: cada una lee Firestore.
    expect(find.byType(PaginaPerfilUsuario, skipOffstage: false), findsNothing);
    await tester.tap(find.text('Cuenta'));
    await tester.pump();
    expect(find.byType(PaginaPerfilUsuario), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(DriverSheet), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  });
}
