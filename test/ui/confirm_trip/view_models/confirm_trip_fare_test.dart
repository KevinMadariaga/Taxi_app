// Regresión: la cadena que fija el valor del servicio no tenía ningún límite.
// `setValorServicio` solo quitaba los no-dígitos, así que `1` y
// `999999999999` se escribían igual en el documento. Un cliente ofertando $1
// spamea a todos los conductores del radio; un cero de más queda persistido.

import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';

import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';

void main() {
  setUpAll(() async {
    // El VM construye repositorios reales por defecto (Firestore).
    await setupFirebaseForTests();
  });

  const punto = LocationModel(position: LatLng(8.24, -73.35));

  // El mínimo depende de la franja horaria, así que se lee del propio VM en
  // vez de hardcodear un número que fallaría de noche.
  ConfirmTripViewModel buildVm(VehicleType tipo) {
    final vm = ConfirmTripViewModel(
      penalties: FakePenaltyRepository(),
      clientId: 'u1',
      origin: punto,
      destination: punto,
      location: FakeLocationRepository(),
      routes: FakeRouteRepository(),
      trips: FakeTripRequestRepository(),
    );
    vm.setVehicle(tipo);
    return vm;
  }

  group('validarValorServicio', () {
    test('rechaza cero y no numéricos', () {
      final vm = buildVm(VehicleType.carro);
      expect(vm.validateFare('0'), isNotNull);
      expect(vm.validateFare(''), isNotNull);
      expect(vm.validateFare('abc'), isNotNull);
    });

    test('rechaza por debajo del mínimo del vehículo', () {
      final vm = buildVm(VehicleType.carro);
      expect(vm.validateFare('1'), isNotNull);
      expect(vm.validateFare('${vm.minFare() - 1}'), isNotNull);
    });

    test('acepta exactamente el mínimo', () {
      final vm = buildVm(VehicleType.carro);
      expect(vm.validateFare('${vm.minFare()}'), isNull);
    });

    test('rechaza el fat-finger por encima del máximo', () {
      final vm = buildVm(VehicleType.carro);
      expect(vm.validateFare('999999999999'), isNotNull);
      expect(vm.validateFare('${vm.maxFare() + 1}'), isNotNull);
    });

    test('la moto admite un mínimo menor que el carro', () {
      final moto = buildVm(VehicleType.moto);
      final carro = buildVm(VehicleType.carro);
      expect(moto.minFare(), lessThan(carro.minFare()));
      // Un valor válido para moto puede no serlo para carro.
      expect(moto.validateFare('${moto.minFare()}'), isNull);
    });

    test('el mensaje de error explica el límite en pesos', () {
      final vm = buildVm(VehicleType.carro);
      final error = vm.validateFare('1');
      expect(error, contains('mínimo'));
      expect(error, contains('\$'));
    });
  });
}
