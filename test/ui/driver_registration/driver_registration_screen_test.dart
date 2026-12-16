import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  setUp(() => fakes = ScreenFakes());

  for (final v in screenVariants) {
    testWidgets('se acomoda y marca lo que falta $v', (tester) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), variant: v);
      expect(find.text('Registra tu vehículo'), findsOneWidget);
      await tapText(tester, 'Enviar registro');
      expect(find.text('Agrega la foto de tu carro.'), findsOneWidget);
      expect(find.text('Escribe la placa de tu carro.'), findsOneWidget);
      expect(find.text('Indica el color de tu carro.'), findsOneWidget);
      await tapText(tester, 'Blanco');
      expect(find.text('Indica el color de tu carro.'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'abc-12');
      await tester.pump();
      expect(find.text('ABC12'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(fakes.users.savedVehicles, isEmpty);
    });
  }

  group('con los datos completos', () {
    setUp(
      () => fakes.users.account = const AccountProfile(
        driver: DriverProfile(
          id: 'u1',
          vehicleType: 'moto',
          plate: 'MOT12A',
          vehiclePhotoUrl: 'https://example.com/m.webp',
          vehicleModel: 'NMAX',
          vehicleColor: 'Negro',
        ),
      ),
    );

    testWidgets('entra como conductor con la bienvenida', (tester) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fakes.users.driverCalls, ['registro']);
      expect(fakes.users.savedVehicles.single.vehicle.type, 'moto');
      expect(fakes.session.cached.role, UserRole.driver);
      expect(
        find.text('ruta /conductor/inicio {mostrarBienvenida: true}'),
        findsOneWidget,
      );
    });

    testWidgets('si falla se queda y avisa', (tester) async {
      fakes.users.driverWriteResult = Result.error(Exception('unavailable'));
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('No se pudo enviar el registro'), findsOneWidget);
      expect(fakes.session.cached.role, isNull);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('la foto de la moto no sirve para un carro', (tester) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.tap(find.text('Carro'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Agrega la foto de tu carro.'), findsOneWidget);
    });
  });
}
