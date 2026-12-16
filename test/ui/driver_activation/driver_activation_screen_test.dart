import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/ui/driver_activation/widgets/activation_dialog.dart';
import 'package:taxi_app/ui/driver_activation/widgets/driver_activation_screen.dart';

import '../../../testing/fakes/fake_external_apps_repository.dart';
import '../../test_helpers/pump_screen.dart';

void main() {
  for (final v in screenVariants) {
    final name =
        '${v.size.width.toInt()} ×${v.scale}${v.dark ? ' en oscuro' : ''}';

    testWidgets('activación a $name', (tester) async {
      final apps = FakeExternalAppsRepository()..succeed = false;
      await ScreenFakes().pump(
        tester,
        Provider<ExternalAppsRepository>.value(
          value: apps,
          child: const DriverActivationScreen(),
        ),
        variant: v,
      );
      expect(find.text('Activa tu servicio'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(find.text('Enviar comprobante'), findsOneWidget);
      await tester.tap(find.text('Escribir por WhatsApp'));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo abrir WhatsApp.'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Bancolombia'), 200);
      expect(find.text(r'$1.000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bienvenida a $name', (tester) async {
      final taps = <String>[];
      await ScreenFakes().pump(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showActivationDialog(
                context,
                onActivate: () => taps.add('activar'),
                onSwitchToClient: () => taps.add('cliente'),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
        variant: v,
      );
      await tapText(tester, 'abrir');
      expect(find.text('Bienvenido a Ride'), findsOneWidget);
      await tapText(tester, 'Activar servicio');
      await tapText(tester, 'Volver a ser cliente');
      expect(taps, ['activar', 'cliente']);
      expect(tester.takeException(), isNull);
    });
  }
}
