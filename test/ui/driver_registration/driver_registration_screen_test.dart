import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_driver_status_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';
import '../vehicle_card/card_test_photo.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late _Fakes fakes;
  setUp(() => fakes = _Fakes());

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

  testWidgets('al abrirlo queda anotado, para recordarle que lo termine', (
    tester,
  ) async {
    await fakes.pump(tester, const DriverRegistrationScreen());
    expect(fakes.users.registrationsStarted, 1);
  });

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

  testWidgets('un cliente validado no ve "valida tu identidad" (RF-32)', (
    tester,
  ) async {
    fakes.status.status = const DriverStatus(identity: IdentityState.verified);
    await fakes.pump(tester, const DriverRegistrationScreen());
    expect(find.textContaining('valida tu identidad'), findsNothing);
    expect(find.text('Identidad validada'), findsOneWidget);
  });

  testWidgets('si no se pudo leer su estado, no le pide validarse', (
    tester,
  ) async {
    fakes.status = _FailingStatus();
    await fakes.pump(tester, const DriverRegistrationScreen());
    expect(tester.takeException(), isNull);
    expect(find.textContaining('valida tu identidad'), findsNothing);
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

    testWidgets('sin las dos fotos de la tarjeta no envía (CA-34)', (
      tester,
    ) async {
      await fakes.pump(tester, const DriverRegistrationScreen(), settle: false);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text('Toma las dos fotos de la tarjeta de propiedad.'),
        findsOneWidget,
      );
      expect(fakes.users.driverCalls, isEmpty);
    });

    testWidgets('entra como conductor con las fotos de la tarjeta', (
      tester,
    ) async {
      await fakes.pumpWithCamera(tester);
      await fakes.takeCard(tester);
      expect(find.text('Fotos de la tarjeta listas'), findsOneWidget);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(fakes.users.driverCalls, ['registro']);
      expect(fakes.users.savedVehicles.single.vehicle.type, 'moto');
      final card = fakes.users.sentCards.single;
      expect(card.photos!.front, same(_front));
      expect(card.photos!.back, same(_back));
      expect(card.reusedId, isNull);
      expect(fakes.session.cached.role, UserRole.driver);
      // Sin validar: siguen las 3 fotos y, al cerrarlas, el inicio.
      expect(find.text('ruta ${RutasApp.validarIdentidad} '), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('ruta /conductor/inicio '), findsOneWidget);
    });

    for (final identity in [
      IdentityState.verified,
      IdentityState.inReview,
      IdentityState.blocked,
    ]) {
      testWidgets('con la identidad ${identity.name} va directo al inicio', (
        tester,
      ) async {
        fakes.status.status = DriverStatus(identity: identity);
        await fakes.pumpWithCamera(tester);
        await fakes.takeCard(tester);
        await tester.tap(find.text('Enviar registro'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('ruta /conductor/inicio '), findsOneWidget);
      });
    }

    testWidgets('si falla se queda, avisa y conserva lo escrito', (
      tester,
    ) async {
      fakes.users.driverWriteResult = Result.error(Exception('unavailable'));
      await fakes.pumpWithCamera(tester);
      await fakes.takeCard(tester);
      await tester.tap(find.text('Enviar registro'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('No se pudo enviar el registro'), findsOneWidget);
      expect(
        find.text('Revisa tu conexión e inténtalo de nuevo.'),
        findsOneWidget,
      );
      expect(fakes.session.cached.role, isNull);
      expect(find.text('MOT12A'), findsOneWidget);
      expect(find.text('Fotos de la tarjeta listas'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('sin permiso de cámara no se envía nada', (tester) async {
      await fakes.pump(
        tester,
        DriverRegistrationScreen(
          takeCardPhoto: () async => throw const AppException(
            'Ride no tiene permiso para usar la '
            'cámara.',
          ),
        ),
        settle: false,
      );
      await _tap(tester, 'Tomar fotos de la tarjeta');
      await _tap(tester, 'Abrir cámara');
      expect(
        find.text('Ride no tiene permiso para usar la cámara.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 6));
      expect(fakes.users.driverCalls, isEmpty);
    });

    group('con la tarjeta suelta de la moto (respuesta 25)', () {
      setUp(
        () => fakes.status.status = const DriverStatus(
          identity: IdentityState.verified,
          cards: {
            'moto': VehicleCard(
              type: 'moto',
              plate: 'MOT12A',
              state: CardState.inReview,
              submissionId: 'e1',
            ),
          },
        ),
      );

      testWidgets('misma placa: "ya enviada", sin cámara, y la reutiliza', (
        tester,
      ) async {
        await fakes.pumpWithCamera(tester);
        expect(find.text('Tarjeta de propiedad ya enviada'), findsOneWidget);
        expect(find.text('Tomar fotos de la tarjeta'), findsNothing);
        await tester.tap(find.text('Enviar registro'));
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
        expect(fakes.users.sentCards.single.reusedId, 'e1');
        expect(fakes.users.sentCards.single.photos, isNull);
        expect(find.text('ruta /conductor/inicio '), findsOneWidget);
      });

      testWidgets('otra placa u otro tipo: pide las fotos', (tester) async {
        await fakes.pumpWithCamera(tester);
        await tester.enterText(
          find.widgetWithText(TextField, 'MOT12A'),
          'XYZ98B',
        );
        await tester.pump();
        expect(find.text('Tarjeta de propiedad ya enviada'), findsNothing);
        expect(find.text('Tomar fotos de la tarjeta'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextField, 'XYZ98B'),
          'mot12a',
        );
        await tester.pump();
        expect(find.text('Tarjeta de propiedad ya enviada'), findsOneWidget);
        await _tap(tester, 'Carro');
        expect(find.text('Tarjeta de propiedad ya enviada'), findsNothing);
      });

      testWidgets('si cambió, avisa y vuelve a pedir las fotos', (
        tester,
      ) async {
        fakes.users.driverWriteResult = const Result.error(
          CardChangedException(),
        );
        await fakes.pumpWithCamera(tester);
        await tester.tap(find.text('Enviar registro'));
        await tester.pump(const Duration(milliseconds: 500));
        expect(
          find.text('Tu tarjeta de propiedad cambió. Toma las fotos de nuevo.'),
          findsOneWidget,
        );
        expect(find.text('Tarjeta de propiedad ya enviada'), findsNothing);
        expect(find.text('Tomar fotos de la tarjeta'), findsOneWidget);
        expect(find.text('MOT12A'), findsOneWidget);
        expect(fakes.session.cached.role, isNull);
        await tester.pump(const Duration(seconds: 6));
      });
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

final _front = cardTestPhoto();
final _back = cardTestPhoto();

class _Fakes extends ScreenFakes {
  FakeDriverStatusRepository status = FakeDriverStatusRepository();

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
    providers: [Provider<DriverStatusRepository>.value(value: status)],
  );

  Future<void> pumpWithCamera(WidgetTester tester) {
    final shots = [_front, _back];
    return pump(
      tester,
      DriverRegistrationScreen(takeCardPhoto: () async => shots.removeAt(0)),
      settle: false,
    );
  }

  /// Frente y reverso, con "Usar foto" en cada una.
  Future<void> takeCard(WidgetTester tester) async {
    await _tap(tester, 'Tomar fotos de la tarjeta');
    for (var i = 0; i < 2; i++) {
      await _tap(tester, 'Abrir cámara');
      await _tap(tester, 'Usar foto');
    }
  }
}

/// Sin `pumpAndSettle`: la foto guardada del vehículo no termina de cargar.
Future<void> _tap(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text).last);
  await tester.pump();
  await tester.tap(find.text(text).last);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

class _FailingStatus extends FakeDriverStatusRepository {
  @override
  Stream<DriverStatus> watch(String uid) =>
      Stream.error(Exception('permission-denied'));
}
