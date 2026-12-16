import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/startup_error/widgets/startup_error_app.dart';

import '../../test_helpers/pump_screen.dart';

void main() {
  for (final v in screenVariants) {
    testWidgets('cabe a ${v.size.width.toInt()} ×${v.scale}'
        '${v.dark ? ' en oscuro' : ''}', (tester) async {
      tester.view.physicalSize = v.size;
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = v.scale;
      tester.platformDispatcher.platformBrightnessTestValue = v.dark
          ? Brightness.dark
          : Brightness.light;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await tester.pumpWidget(StartupErrorApp(detail: 'causa ' * 60));
      await tester.pumpAndSettle();
      expect(find.text('No se pudo iniciar la aplicación'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
