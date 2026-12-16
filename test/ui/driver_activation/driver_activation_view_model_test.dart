import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/ui/driver_activation/view_models/driver_activation_view_model.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

const _laura = AccountProfile(
  firstName: 'Laura',
  lastName: 'Gómez',
  phone: '3001234567',
  photoUrl: 'foto',
  driver: DriverProfile(
    id: 'd1',
    vehicleType: 'moto',
    vehicleModel: 'Boxer',
    vehicleColor: 'Negra',
    plate: 'abc12d',
  ),
);

void main() {
  test('el mensaje dice quién es y con qué vehículo', () {
    final message = activationMessage(_laura);
    expect(message, startsWith('Hola, quiero activar el servicio'));
    expect(message, contains('Soy Laura Gómez y me registré en la app'));
    expect(message, contains('Celular: 3001234567'));
    expect(message, contains('Vehículo: Moto Boxer Negra — placa ABC12D'));
    expect(message, contains('Adjunto el comprobante'));
  });

  test('sin el perfil no inventa datos', () {
    final message = activationMessage(null);
    expect(message, contains('Soy un conductor registrado'));
    expect(message, isNot(contains('Celular:')));
    expect(message, isNot(contains('Vehículo:')));
  });

  test(
    'marca lo que falta y envía el comprobante al WhatsApp de Ride',
    () async {
      final apps = FakeExternalAppsRepository();
      final users = FakeUserRepository()..account = _laura;
      final vm = DriverActivationViewModel(
        auth: FakeAuthRepository(currentUserId: 'd1'),
        users: users,
        externalApps: apps,
      );
      addTearDown(vm.dispose);
      expect(vm.hasPhoto, isNull);
      await pumpEventQueue();
      expect(vm.hasPhoto, isTrue);
      expect(vm.hasPlate, isTrue);
      expect(vm.hasVehiclePhoto, isFalse);

      expect(await vm.writeOnWhatsApp(), isTrue);
      expect(apps.opened.single.phone, AppConstants.whatsappContacto);
      expect(apps.opened.single.message, contains('Laura'));
    },
  );
}
