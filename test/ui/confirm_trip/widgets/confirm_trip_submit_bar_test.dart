import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/ui/confirm_trip/widgets/confirm_trip_submit_bar.dart';

import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';

void main() {
  const punto = LocationModel(position: LatLng(8.24, -73.35));

  Future<(FakeTripRequestRepository, List<String>)> montar(
    WidgetTester tester, {
    required bool vehicleChosen,
  }) async {
    final trips = FakeTripRequestRepository();
    final created = <String>[];
    final vm = ConfirmTripViewModel(
      penalties: FakePenaltyRepository(),
      clientId: 'u1',
      origin: punto,
      destination: punto,
      vehicle: VehicleType.moto,
      vehicleChosen: vehicleChosen,
      location: FakeLocationRepository(),
      routes: FakeRouteRepository(),
      trips: trips,
    );
    addTearDown(vm.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChangeNotifierProvider.value(
            value: vm,
            child: ConfirmTripSubmitBar(onCreated: created.add),
          ),
        ),
      ),
    );
    return (trips, created);
  }

  testWidgets('con el vehículo ya elegido busca directo, sin la modal', (
    tester,
  ) async {
    final (trips, created) = await montar(tester, vehicleChosen: true);
    await tester.tap(find.text('Buscar conductor'));
    await tester.pumpAndSettle();
    expect(trips.drafts.single.vehicle, VehicleType.moto);
    expect(created, ['s1']);
  });

  testWidgets('sin vehículo elegido primero pregunta cuál', (tester) async {
    final (trips, created) = await montar(tester, vehicleChosen: false);
    await tester.tap(find.text('Buscar conductor'));
    await tester.pumpAndSettle();
    expect(trips.drafts, isEmpty);
    expect(created, isEmpty);
    expect(find.text('Moto'), findsWidgets);
  });
}
