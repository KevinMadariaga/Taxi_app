import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/vehicle_card/widgets/vehicle_card_screen.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_driver_status_repository.dart';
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

  late _Fakes fakes;
  setUp(() {
    fakes = _Fakes();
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
      await tester.ensureVisible(find.text('Moto'));
      await tester.pump();
      await tester.tap(find.text('Moto'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Usar moto'), findsOneWidget);
      expect(find.text('MOT12A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cambiar el modelo del vehículo en uso llega al pasajero, sin '
      'pedir la tarjeta (004 RF-40)', (tester) async {
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    await tester.enterText(find.byType(TextField).at(1), 'Aveo');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Continuar'), findsNothing);
    final saved = fakes.users.savedVehicles.single;
    expect(saved.inUse, isTrue);
    expect(saved.vehicle.plate, 'ABC123');
    expect(saved.vehicle.model, 'Aveo');
    expect(saved.vehicle.photoUrl, _car.photoUrl);
    expect(fakes.users.sentCards, isEmpty);
    expect(find.text('Carro guardado'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('otro modelo de un vehículo aprobado: avisa que vuelve a '
      'revisión y no pide la tarjeta', (tester) async {
    fakes.status.program = const CommissionProgram(requiresCard: true);
    fakes.status.status = const DriverStatus(
      cards: {'carro': VehicleCard(type: 'carro', state: CardState.approved)},
    );
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    await tester.enterText(find.byType(TextField).at(1), 'Aveo');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Vuelve a revisión'), findsOneWidget);
    expect(
      find.textContaining('hasta que lo apruebe, no podrás trabajar'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancelar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(fakes.users.savedVehicles, isEmpty);
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Continuar'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(fakes.users.savedVehicles.single.vehicle.model, 'Aveo');
    expect(fakes.users.sentCards, isEmpty);
    expect(find.text('Un administrador revisará el cambio.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('moto rechazada por el vehículo: dice el motivo y pide sus datos '
      'antes de otra tarjeta', (tester) async {
    fakes.users.account = const AccountProfile(
      driver: DriverProfile(id: 'u1', vehicleType: 'carro'),
      vehicles: [
        _car,
        Vehicle(type: 'moto', plate: 'MOT12A'),
      ],
    );
    fakes.status.status = const DriverStatus(
      cards: {
        'carro': VehicleCard(type: 'carro', state: CardState.approved),
        'moto': VehicleCard(
          type: 'moto',
          state: CardState.rejected,
          rejection: IdentityRejection(
            byPhotos: false,
            reason: 'No es esa moto',
          ),
        ),
      },
    );
    await fakes.pump(tester, const VehiclesScreen(), settle: false);
    expect(find.text('Aprobada'), findsOneWidget);
    await tester.tap(find.text('Moto'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Por corregir: No es esa moto'), findsOneWidget);
    expect(find.textContaining('Completa la foto'), findsOneWidget);
    expect(find.text('Subir de nuevo'), findsNothing);
  });

  group('placa nueva o vehículo nuevo (004 RF-40)', () {
    Future<void> changePlate(WidgetTester tester) async {
      await fakes.pump(tester, const VehiclesScreen(), settle: false);
      await tester.enterText(find.byType(TextField).first, 'new456');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('pide la tarjeta; "Cancelar" no guarda', (tester) async {
      await changePlate(tester);
      expect(find.text('Tarjeta de propiedad'), findsWidgets);
      expect(
        find.text(
          'Para guardar este cambio, toma las fotos de la tarjeta de '
          'propiedad. Un administrador la revisará. Mientras tanto puedes '
          'seguir trabajando.',
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.text('Cancelar')).dx,
        lessThan(tester.getCenter(find.text('Continuar')).dx),
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fakes.users.savedVehicles, isEmpty);
      expect(find.text('NEW456'), findsOneWidget);
    });

    testWidgets('con la exigencia encendida, su texto', (tester) async {
      fakes.status.program = const CommissionProgram(requiresCard: true);
      await changePlate(tester);
      expect(
        find.text(
          'Para guardar este cambio, toma las fotos de la tarjeta de '
          'propiedad. Un administrador la revisará y, hasta que la apruebe, '
          'no podrás trabajar con este vehículo.',
        ),
        findsOneWidget,
      );
    });

    for (final requires in [false, true]) {
      testWidgets('con la tarjeta aprobada avisa que la pierde '
          '(exigencia $requires, respuesta 26)', (tester) async {
        fakes.status.program = CommissionProgram(requiresCard: requires);
        fakes.status.status = const DriverStatus(
          cards: {
            'carro': VehicleCard(type: 'carro', state: CardState.approved),
          },
        );
        await changePlate(tester);
        expect(
          find.textContaining(
            'Tu tarjeta aprobada deja de valer y tendrás que enviarla de '
            'nuevo.',
          ),
          findsOneWidget,
        );
      });
    }

    testWidgets('"Continuar" abre la captura; salir sin las fotos no guarda', (
      tester,
    ) async {
      await changePlate(tester);
      await tester.tap(find.text('Continuar'));
      await _settle(tester);
      expect(find.byType(VehicleCardScreen), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await _settle(tester);
      expect(find.byType(VehicleCardScreen), findsNothing);
      expect(fakes.users.savedVehicles, isEmpty);
      expect(fakes.users.sentCards, isEmpty);
    });

    testWidgets('con otra en revisión avisa y no pide fotos', (tester) async {
      fakes.status.status = const DriverStatus(
        cards: {'carro': VehicleCard(type: 'carro', state: CardState.inReview)},
      );
      await changePlate(tester);
      expect(
        find.text(
          'Ya hay una tarjeta de propiedad en revisión para este vehículo. '
          'Podrás cambiar la placa cuando un administrador la revise.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continuar'), findsNothing);
      expect(fakes.users.savedVehicles, isEmpty);
    });

    testWidgets('sin el estado de la tarjeta no cambia la placa', (
      tester,
    ) async {
      await fakes.pump(tester, const VehiclesScreen(), settle: false);
      fakes.status.emitError(Exception('sin red'));
      await tester.pump();
      await tester.enterText(find.byType(TextField).first, 'new456');
      await tester.tap(find.text('Guardar cambios'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(
          'No se pudo comprobar tu tarjeta de propiedad. Revisa tu conexión '
          'e intenta de nuevo.',
        ),
        findsOneWidget,
      );
      expect(find.text('Continuar'), findsNothing);
      expect(fakes.users.savedVehicles, isEmpty);
    });

    testWidgets('la moto sin registrar también la pide', (tester) async {
      fakes.users.account = const AccountProfile(
        driver: DriverProfile(id: 'u1', vehicleType: 'carro'),
        vehicles: [_car],
      );
      await fakes.pump(tester, const VehiclesScreen(), settle: false);
      await tester.tap(find.text('Moto'));
      await tester.pump(const Duration(milliseconds: 300));
      // Sin foto no llega al diálogo: primero se marca lo que falta.
      await tester.tap(find.text('Guardar'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Agrega la foto de tu moto.'), findsOneWidget);
      expect(find.text('Continuar'), findsNothing);
    });
  });

  group('estado de la tarjeta (004 RF-41)', () {
    for (final (card, label) in [
      (null, 'Sin enviar'),
      (
        const VehicleCard(type: 'carro', state: CardState.inReview),
        'En revisión',
      ),
      (const VehicleCard(type: 'carro', state: CardState.approved), 'Aprobada'),
      (
        const VehicleCard(
          type: 'carro',
          state: CardState.rejected,
          rejection: IdentityRejection(byPhotos: false, reason: 'Borrosa'),
        ),
        'Por corregir: Borrosa',
      ),
    ]) {
      testWidgets(label, (tester) async {
        fakes.status.status = DriverStatus(cards: {'carro': ?card});
        await fakes.pump(tester, const VehiclesScreen(), settle: false);
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.text('Tarjeta de propiedad'), findsOneWidget);
        expect(find.text(label), findsOneWidget);
        final upload = switch (card?.state) {
          null => 'Subir tarjeta',
          CardState.rejected => 'Subir de nuevo',
          _ => null,
        };
        if (upload == null) {
          expect(find.text('Subir tarjeta'), findsNothing);
          expect(find.text('Subir de nuevo'), findsNothing);
          return;
        }
        await tester.ensureVisible(find.text(upload));
        await tester.tap(find.text(upload));
        await _settle(tester);
        expect(
          find.text('ruta ${RutasApp.tarjetaPropiedad} {tipo: carro}'),
          findsOneWidget,
        );
      });
    }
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
    await tester.enterText(find.byType(TextField).at(1), 'Aveo');
    await tester.tap(find.text('Guardar cambios'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No se pudo guardar'), findsOneWidget);
    expect(find.text('Aveo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Las de siempre más el estado del conductor, que lee "Mis vehículos".
class _Fakes extends ScreenFakes {
  final status = FakeDriverStatusRepository();

  @override
  Future<void> pump(
    WidgetTester tester,
    Widget screen, {
    ({Size size, double scale, bool dark}) variant = (
      size: const Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
    bool settle = true,
    List<SingleChildWidget> providers = const [],
  }) => super.pump(
    tester,
    screen,
    variant: variant,
    settle: settle,
    providers: [
      Provider<DriverStatusRepository>.value(value: status),
      ...providers,
    ],
  );
}
