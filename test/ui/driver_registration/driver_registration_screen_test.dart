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
      // El color se elige de una lista desplegable.
      await tapText(tester, 'Elige el color');
      await tapText(tester, 'Blanco');
      expect(find.text('Indica el color de tu carro.'), findsNothing);
      expect(find.text('Escribe el color'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'abc-12');
      await tester.pump();
      expect(find.text('ABC12'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(fakes.users.savedVehicles, isEmpty);
    });
  }

  testWidgets('dice que validar la identidad hace falta para aceptar, válido '
      'en las dos fases (002 RF-47)', (tester) async {
    await fakes.pump(tester, const DriverRegistrationScreen());
    expect(
      find.text(
        'Después valida tu identidad: cuando un administrador la apruebe, '
        'podrás aceptar viajes.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('recibir viajes'), findsNothing);
  });

  testWidgets('"Otro" deja escribir un color que no está en la lista', (
    tester,
  ) async {
    await fakes.pump(tester, const DriverRegistrationScreen());
    await tapText(tester, 'Elige el color');
    // Es la última de la lista: hay que bajar en el menú.
    await tester.scrollUntilVisible(
      find.text('Otro'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, 'Otro');
    await tester.enterText(
      find.widgetWithText(TextField, 'Escribe el color'),
      'Morado',
    );
    await tester.pump();
    expect(find.text('Morado'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('volver a elegir "Otro" no borra el color escrito', (
    tester,
  ) async {
    fakes.users.account = const AccountProfile(
      driver: DriverProfile(id: 'u1', vehicleColor: 'Gris oscuro'),
    );
    await fakes.pump(tester, const DriverRegistrationScreen());
    expect(find.text('Gris oscuro'), findsOneWidget);
    await tapText(tester, 'Otro');
    await tester.scrollUntilVisible(
      find.text('Otro').last,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tapText(tester, 'Otro');
    expect(find.text('Gris oscuro'), findsOneWidget);
  });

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

    testWidgets('el color guardado aparece elegido en la lista', (
      tester,
    ) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Negro'), findsOneWidget);
      expect(find.text('Elige el color'), findsNothing);
    });

    testWidgets('entra como conductor', (tester) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fakes.users.driverCalls, ['registro']);
      expect(fakes.users.savedVehicles.single.vehicle.type, 'moto');
      expect(fakes.session.cached.role, UserRole.driver);
      expect(find.text('ruta /conductor/inicio '), findsOneWidget);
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
