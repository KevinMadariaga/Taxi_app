import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/ui/safety/widgets/safety_screen.dart';
import 'package:taxi_app/utils/result.dart';

import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

const _mom = ContactoEmergencia(nombre: 'Mamá', telefono: '3001234567');

void main() {
  setUpAll(setupFirebaseForTests);

  late ScreenFakes fakes;
  setUp(() => fakes = ScreenFakes());

  Future<void> add(WidgetTester tester, String name, String phone) async {
    await tester.ensureVisible(find.textContaining('Agregar contacto'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Agregar contacto'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), name);
    await tester.enterText(find.byType(TextFormField).at(1), phone);
    await tapText(tester, 'Guardar');
  }

  // Regresión: "A RenderFlex overflowed by 42 pixels" al agregar el 5.º.
  for (final v in screenVariants) {
    testWidgets('5 contactos caben en la hoja $v', (tester) async {
      addTearDown(tester.view.resetViewInsets);
      await fakes.pump(tester, const SafetyScreen(isDriver: false), variant: v);
      expect(find.text('123'), findsOneWidget);
      await tapText(tester, 'Contactos de emergencia');
      for (var i = 0; i < 5; i++) {
        await add(tester, 'Contacto $i', '300123456$i');
      }
      if (v.scale == 1) {
        // El teclado todavía cerrándose, como pasaba en el teléfono.
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('5/5'), findsOneWidget);
      expect(fakes.users.contacts, hasLength(5));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('si no cargan no se puede agregar encima; se reintenta', (
    tester,
  ) async {
    fakes.users.contacts = null;
    await fakes.pump(tester, const SafetyScreen(isDriver: false));
    expect(find.textContaining('No se pudieron cargar'), findsOneWidget);

    fakes.users.contacts = [_mom];
    await tapText(tester, 'Contactos de emergencia');
    expect(find.text('1 de 5 contactos agregados'), findsOneWidget);
    expect(find.textContaining('Agregar contacto'), findsNothing);

    await tapText(tester, 'Contactos de emergencia');
    await add(tester, 'Papá', '3109876543');
    expect(fakes.users.contacts!.map((c) => c.nombre), ['Mamá', 'Papá']);
  });

  testWidgets('si falla el guardado vuelve la lista anterior', (tester) async {
    fakes.users
      ..contacts = [_mom]
      ..saveContactsResult = Result.error(Exception('unavailable'));
    await fakes.pump(tester, const SafetyScreen(isDriver: false));
    await tapText(tester, 'Contactos de emergencia');
    await tester.tap(find.byTooltip('Quitar contacto'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo guardar'), findsOneWidget);
    await tapText(tester, 'Entendido');
    expect(find.text('Mamá'), findsOneWidget);
  });

  testWidgets('el soporte de seguridad abre el chat del conductor', (
    tester,
  ) async {
    await fakes.pump(tester, const SafetyScreen(isDriver: true));
    await tapText(tester, 'Soporte de seguridad');
    expect(
      find.text('ruta /soporte/chat {userType: conductor}'),
      findsOneWidget,
    );
  });
}
