import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/vehicle_card/widgets/vehicle_card_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';
import 'card_test_photo.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  setUp(() => fakes = ScreenFakes());

  Future<void> takeBoth(WidgetTester tester) async {
    for (var i = 0; i < 2; i++) {
      await tapText(tester, 'Abrir cámara');
      await tapText(tester, 'Usar foto');
    }
  }

  for (final v in screenVariants) {
    testWidgets('marco guía, vista previa y reverso $v', (tester) async {
      await fakes.pump(
        tester,
        VehicleCardScreen(type: 'moto', takePhoto: () async => cardTestPhoto()),
        variant: v,
      );
      expect(find.text('Foto del frente'), findsOneWidget);
      expect(find.textContaining('de tu moto'), findsOneWidget);
      expect(find.text('Paso 1 de 2'), findsOneWidget);
      // Solo la cámara: no hay galería (RF-39).
      expect(find.textContaining('Galería'), findsNothing);
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Abrir cámara');
      expect(find.text('Repetir'), findsOneWidget);
      expect(find.text('Usar foto'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Usar foto');
      expect(find.text('Foto del reverso'), findsOneWidget);
      expect(find.text('Paso 2 de 2'), findsOneWidget);
      expect(find.text('Repetir'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('con las dos fotos se cierra y no envía nada', (tester) async {
    await fakes.pump(
      tester,
      VehicleCardScreen(type: 'carro', takePhoto: () async => cardTestPhoto()),
    );
    await takeBoth(tester);
    expect(find.text('anterior'), findsOneWidget);
    expect(fakes.users.sentCards, isEmpty);
  });

  testWidgets('cancelar la cámara se queda en el marco', (tester) async {
    await fakes.pump(
      tester,
      VehicleCardScreen(type: 'carro', takePhoto: () async => null),
    );
    await tapText(tester, 'Abrir cámara');
    expect(find.text('Foto del frente'), findsOneWidget);
    expect(find.text('Usar foto'), findsNothing);
  });

  group('tarjeta suelta', () {
    testWidgets('la envía y se cierra', (tester) async {
      await fakes.pump(
        tester,
        VehicleCardScreen(
          type: 'moto',
          submits: true,
          takePhoto: () async => cardTestPhoto(),
        ),
      );
      await takeBoth(tester);
      expect(fakes.users.sentCards.single.type, 'moto');
      expect(find.text('anterior'), findsOneWidget);
    });

    testWidgets('sin red avisa y se queda en el reverso', (tester) async {
      fakes.users.driverWriteResult = Result.error(Exception('unavailable'));
      await fakes.pump(
        tester,
        VehicleCardScreen(
          type: 'moto',
          submits: true,
          takePhoto: () async => cardTestPhoto(),
        ),
      );
      await takeBoth(tester);
      expect(find.text('No se pudo enviar la tarjeta'), findsOneWidget);
      expect(find.text('Usar foto'), findsOneWidget);
      expect(fakes.users.sentCards, isEmpty);
      await tester.pump(const Duration(seconds: 6));
    });
  });
}
