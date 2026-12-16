import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

const _car = Vehicle(
  type: 'carro',
  photoUrl: 'https://example.com/c.webp',
  plate: 'ABC123',
  model: 'Spark',
  color: 'Rojo',
);
const _bike = Vehicle(
  type: 'moto',
  photoUrl: 'https://example.com/m.webp',
  plate: 'MOT12A',
  model: 'NMAX',
  color: 'Negro',
);

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  setUp(() {
    fakes = ScreenFakes();
    fakes.users.account = const AccountProfile(
      driver: DriverProfile(id: 'u1', vehicleType: 'carro'),
      vehicles: [_car, _bike],
    );
  });

  for (final v in screenVariants) {
    testWidgets('se acomoda $v', (tester) async {
      await fakes.pump(
        tester,
        const VehiclesScreen(),
        variant: v,
        settle: false,
      );
      expect(find.text('En uso'), findsOneWidget);
      expect(find.text('Guardar cambios'), findsOneWidget);
      await tester.tap(find.text('Moto'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Usar moto'), findsOneWidget);
      expect(find.text('MOT12A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cambiar la placa del vehículo en uso llega al pasajero', (
    tester,
  ) async {
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    await tester.enterText(find.byType(TextField).first, 'new456');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    final saved = fakes.users.savedVehicles.single;
    expect(saved.inUse, isTrue);
    expect(saved.vehicle.plate, 'NEW456');
    expect(saved.vehicle.photoUrl, _car.photoUrl);
    expect(find.text('Carro guardado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('la moto se guarda sin ponerla en uso, o se usa y se cierra', (
    tester,
  ) async {
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    await tester.tap(find.text('Moto'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Guardar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(fakes.users.savedVehicles.single.inUse, isFalse);

    await tester.tap(find.text('Usar moto'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(fakes.users.savedVehicles.last.inUse, isTrue);
    expect(find.text('Mis vehículos'), findsNothing);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('marca todo lo que falta', (tester) async {
    fakes.users.account = const AccountProfile(driver: DriverProfile(id: 'u1'));
    await fakes.pump(tester, const VehiclesScreen());
    await tapText(tester, 'Guardar cambios');
    expect(find.text('Agrega la foto de tu carro.'), findsOneWidget);
    expect(find.text('Escribe la placa de tu carro.'), findsOneWidget);
    await tapText(tester, 'Moto');
    expect(find.text('Placa de la moto'), findsOneWidget);
    expect(find.text('Agrega la foto de tu carro.'), findsNothing);
    expect(fakes.users.savedVehicles, isEmpty);
  });

  testWidgets('sin conexión no deja guardar encima y se puede reintentar', (
    tester,
  ) async {
    final account = fakes.users.account;
    fakes.users.account = null;
    await fakes.pump(tester, const VehiclesScreen());
    expect(find.text('No pudimos cargar tus vehículos'), findsOneWidget);
    expect(find.text('Guardar cambios'), findsNothing);

    fakes.users.account = account;
    await tester.tap(find.text('Reintentar'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Spark'), findsOneWidget);
  });

  testWidgets('si falla el guardado avisa y conserva lo escrito', (
    tester,
  ) async {
    fakes.users.driverWriteResult = Result.error(Exception('unavailable'));
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    await tester.enterText(find.byType(TextField).first, 'NEW456');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No se pudo guardar'), findsOneWidget);
    expect(find.text('NEW456'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}
