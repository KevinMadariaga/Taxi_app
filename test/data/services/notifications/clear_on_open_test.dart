import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';

void main() {
  testWidgets('la bandeja se vacía al abrir y al volver de segundo plano', (
    tester,
  ) async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    var limpiezas = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'cancelAll') limpiezas++;
        return null;
      },
    );
    Future<void> pasarPor(List<AppLifecycleState> estados) async {
      for (final estado in estados) {
        tester.binding.handleAppLifecycleStateChanged(estado);
      }
      await tester.pump();
    }

    await LocalNotificationsService.instance.clearOnOpen();
    expect(limpiezas, 1);

    // Bajar la cortina no es salir de la app.
    await pasarPor([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    expect(limpiezas, 1);

    await pasarPor([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    expect(limpiezas, 2);
  });
}
