import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/notifications/notification_inbox_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';

void main() {
  testWidgets('cancelado antes de ir en ruta: se borra de la bandeja y queda '
      'en la campana', (tester) async {
    SharedPreferences.setMockInitialValues({});
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    final calls = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        calls.add(call);
        return call.method == 'initialize' ? true : null;
      },
    );

    final handled = firebaseMessagingBackgroundHandler(
      const RemoteMessage(
        messageId: 'm1',
        notification: RemoteNotification(title: 'Viaje cancelado', body: 'b'),
        data: {
          'type': 'trip_status_change',
          'estado': 'cancelado',
          'solicitudId': 's1',
          'notifClave': 'trip_status_change_s1',
          'notifId': '99',
          'title': 'Viaje cancelado',
          'body': 'El cliente canceló el viaje.',
          'canal': 'viaje_cancelado_v1',
          'efimera': '1',
        },
      ),
    );

    await tester.pump(ephemeralLife - const Duration(seconds: 1));
    expect(calls.where((c) => c.method == 'cancel'), isEmpty);
    await tester.pump(const Duration(seconds: 1));
    await handled;
    expect(calls.where((c) => c.method == 'show'), isEmpty);
    expect(
      calls.where((c) => c.method == 'cancel').map((c) => c.arguments['id']),
      contains(99),
    );
    await NotificationInboxService.instance.load();
    expect(
      NotificationInboxService.instance.items.value.single.type,
      NotificationInboxService.tripCancelledType,
    );
  });
}
