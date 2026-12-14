import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';
import 'package:taxi_app/ui/trip_search/widgets/counteroffers_dialog.dart';
import 'package:taxi_app/ui/trip_search/widgets/search_status_panel.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeTripRequestRepository trips;
  late TripSearchViewModel vm;

  setUp(() {
    trips = FakeTripRequestRepository();
    vm = TripSearchViewModel(
      requestId: 's1',
      trips: trips,
      presence: FakeDriverPresenceRepository(),
      alerts: FakeTripAlertsRepository(),
      session: FakeSessionRepository(),
      routes: FakeRouteRepository(),
      location: FakeLocationRepository(),
      auth: FakeAuthRepository(),
      pickup: const Coordinates(8.24, -73.35),
    );
  });

  tearDown(() => vm.dispose());

  Future<void> emit(WidgetTester tester, List<Counteroffer> offers) async {
    trips.emit(
      TripSearch(
        status: SolicitudEstado.buscando,
        fare: 12000,
        vehicle: VehicleType.moto,
        offers: offers,
      ),
    );
    await tester.pump();
  }

  for (final size in [const Size(320, 568), const Size(800, 1280)]) {
    testWidgets('el panel entra sin overflow en ${size.width}x${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      vm.start(onAssigned: () async {}, onEnded: (_) async {});
      await emit(tester, const []);

      var edited = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ListenableBuilder(
                listenable: vm,
                builder: (_, _) => SearchStatusPanel(
                  vm: vm,
                  exiting: false,
                  margin: 16,
                  onEditOffer: () => edited++,
                  onChangeVehicle: (_) {},
                  onNotifyMe: () {},
                  onCancel: () {},
                ),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Buscando conductor'), findsOneWidget);
      expect(find.text('\$12.000'), findsOneWidget);
      expect(find.text('Tu oferta · Moto'), findsOneWidget);
      await tester.tap(find.text('Editar'));
      expect(edited, 1);
      expect(tester.takeException(), isNull);
      vm.stopTracking();
    });
  }

  testWidgets('ofertas: la más barata primero y avisa al quedar vacías', (
    tester,
  ) async {
    vm.start(onAssigned: () async {}, onEnded: (_) async {});
    final accepted = <String>[];
    var emptied = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: CounteroffersDialog(
          vm: vm,
          responding: const {},
          onAccept: accepted.add,
          onReject: (_) {},
          onEmpty: () => emptied++,
        ),
      ),
    );
    await emit(tester, const [
      Counteroffer(driverId: 'a', driverName: 'Ana', fare: 15000),
      Counteroffer(driverId: 'b', driverName: 'Beto', fare: 13000),
    ]);

    expect(find.text('2 conductores te ofertaron'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Beto')).dy,
      lessThan(tester.getTopLeft(find.text('Ana')).dy),
    );
    await tester.tap(find.text('Aceptar').first);
    expect(accepted, ['b']);

    await emit(tester, const []);
    await tester.pump();
    expect(emptied, greaterThan(0));
    vm.stopTracking();
  });
}
