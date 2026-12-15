import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/ui/driver_home/widgets/connect_button.dart';
import 'package:taxi_app/ui/driver_home/widgets/counteroffer_sheet.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_home_dialogs.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_profile_card.dart';
import 'package:taxi_app/ui/driver_home/widgets/incoming_requests_list.dart';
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

  const request = OpenTripRequest(
    id: 'a',
    clientId: 'cli',
    pickup: Coordinates(10, 10),
    pickupAddress: 'Carrera 7 con calle 21, barrio El Centro, junto al parque',
    fare: 10000,
    distanceKm: 0.35,
  );

  Future<BuildContext> pump(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext ctx;
    await tester.pumpWidget(
      ScreenUtilInit(
        designSize: const Size(390, 844),
        builder: (_, _) => MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) {
                ctx = c;
                return child;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    return ctx;
  }

  for (final size in [const Size(320, 568), const Size(800, 1280)]) {
    testWidgets('las piezas del inicio entran en ${size.width}', (
      tester,
    ) async {
      var opened = '';
      var taps = 0;
      await pump(
        tester,
        Column(
          children: [
            const DriverProfileCard(
              name: 'Maximiliano Hernández Castellanos',
              photoUrl: null,
              rating: 4.5,
              ratingCount: 12,
            ),
            Expanded(
              child: IncomingRequestsList(
                requests: const [request],
                onTap: (r) => opened = r.id,
              ),
            ),
            ConnectButton(
              isConnected: true,
              isLoading: false,
              onPressed: () => taps++,
            ),
          ],
        ),
        size: size,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('350 m'), findsOneWidget);
      await tester.tap(find.text('Recoger en'));
      await tester.tap(find.text('Conectado'));
      expect(opened, 'a');
      expect(taps, 1);
    });

    testWidgets('el aviso de ubicación entra en ${size.width}', (tester) async {
      final ctx = await pump(tester, const SizedBox(), size: size);
      final answer = explainBackgroundLocation(ctx);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Activar ubicación'));
      await tester.pumpAndSettle();
      expect(await answer, isTrue);
    });
  }

  group('contraoferta', () {
    late FakeTripRequestRepository trips;
    late DriverHomeViewModel vm;

    Future<void> open(WidgetTester tester) async {
      trips = FakeTripRequestRepository();
      final users = FakeUserRepository();
      vm = DriverHomeViewModel(
        auth: FakeAuthRepository(currentUserId: 'c1'),
        users: users,
        trips: trips,
        presence: FakeDriverPresenceRepository(),
        location: FakeLocationRepository(),
        routes: FakeRouteRepository(),
        alerts: FakeTripAlertsRepository(),
        session: FakeSessionRepository(),
      )..start();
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
      final ctx = await pump(tester, const SizedBox());
      vm.openRequest(request);
      showCounterofferSheet(ctx, vm);
      await tester.pumpAndSettle();
    }

    // Al final del cuerpo: el latido de presencia es un Timer vivo.
    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      vm.dispose();
    }

    testWidgets('envía el valor sugerido y la confirmación se cierra sola', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('11000'), findsOneWidget);
      await tester.tap(find.text('\$12.000'));
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(trips.calls, contains('contraoferta:a:12000'));
      expect(find.text('Contraoferta enviada'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Contraoferta enviada'), findsNothing);
      await close(tester);
    });

    testWidgets('si falla, la hoja sigue abierta y dice por qué', (
      tester,
    ) async {
      await open(tester);
      trips.writeResult = const Result.error(RequestUnavailableException());
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Enviar contraoferta'),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Otro conductor la tomó'), findsOneWidget);
      await close(tester);
    });
  });
}
