import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';

void main() {
  const origin = LocationModel(position: LatLng(8.24, -73.35));
  const destination = LocationModel(
    position: LatLng(8.26, -73.37),
    title: 'Terminal',
    subtitle: 'Terminal de transportes',
  );

  late FakeRouteRepository routes;
  late FakeTripRequestRepository trips;

  ConfirmTripViewModel build() => ConfirmTripViewModel(
    penalties: FakePenaltyRepository(),
    clientId: 'u1',
    origin: origin,
    destination: destination,
    vehicle: VehicleType.moto,
    location: FakeLocationRepository(address: 'Calle 10'),
    routes: routes,
    trips: trips,
  );

  setUp(() {
    routes = FakeRouteRepository(distanceKm: 4);
    trips = FakeTripRequestRepository();
  });

  test('load traza la ruta, busca la recogida y ajusta la tarifa', () async {
    final vm = build();
    addTearDown(vm.dispose);
    await vm.load();
    expect(vm.originAddress, 'Calle 10');
    expect(vm.routeDistanceKm, 4);
    expect(vm.polylines, hasLength(1));
    expect(vm.fare, vm.fareFor(VehicleType.moto));
  });

  test('avisa la penalización pendiente del cliente', () async {
    final penalties = FakePenaltyRepository(pending: true);
    final vm = ConfirmTripViewModel(
      penalties: penalties,
      clientId: 'u1',
      origin: origin,
      destination: destination,
      location: FakeLocationRepository(),
      routes: routes,
      trips: trips,
    );
    addTearDown(vm.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(penalties.asked, [('u1', false)]);
    expect(vm.owesPenalty, isTrue);
  });

  test('cambiar el destino vuelve a trazar la ruta', () async {
    final vm = build();
    addTearDown(vm.dispose);
    await vm.load();
    await vm.setDestination(const LatLng(8.3, -73.4), address: 'Parque');
    await Future<void>.delayed(Duration.zero);
    expect(vm.destination.title, 'Parque');
    expect(routes.traces, 2);
  });

  test('create manda lo elegido en pantalla', () async {
    final vm = build();
    addTearDown(vm.dispose);
    await vm.load();
    vm
      ..setPaymentMethod('Nequi')
      ..setComment('  portón blanco ')
      ..setFare('12.000');
    await vm.create.execute();

    expect(vm.create.result, isA<Ok<CreateTripOutcome>>());
    final draft = trips.drafts.single;
    expect(draft.vehicle, VehicleType.moto);
    expect(draft.paymentMethod, 'Nequi');
    expect(draft.comment, 'portón blanco');
    expect(draft.fare, '12000');
    expect(draft.destination.address, 'Terminal de transportes');
    expect(draft.origin.position.latitude, 8.24);
  });

  test('un error llega como Result, no como excepción', () async {
    trips.outcome = const Result.error(AppException('Sin sesión'));
    final vm = build();
    addTearDown(vm.dispose);
    await vm.create.execute();
    expect(vm.create.error, isTrue);
    expect(vm.isSubmitting, isFalse);
  });
}
