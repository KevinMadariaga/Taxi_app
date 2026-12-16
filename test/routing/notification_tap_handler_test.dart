import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/features/phone_auth/screens/admin_hub_screen.dart';
import 'package:taxi_app/routing/notification_tap_handler.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

import '../test_helpers/firebase_test_setup.dart';

class _Pushed extends NavigatorObserver {
  final routes = <Route<dynamic>>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      routes.add(route);
}

void main() {
  setUpAll(setupFirebaseForTests);

  testWidgets('cada notificación abre su pantalla', (tester) async {
    final pushed = _Pushed();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: appNavigatorKey,
        navigatorObservers: [pushed],
        home: const Text('inicio'),
      ),
    );
    final context = tester.element(find.text('inicio'));
    // Sin `pump` no se construye: basta con saber qué pantalla es.
    Widget? open(String? payload) {
      pushed.routes.clear();
      handleNotificationTap(payload);
      if (pushed.routes.isEmpty) return null;
      return (pushed.routes.single as MaterialPageRoute<dynamic>).builder(
        context,
      );
    }

    expect((open('admin_hub:2')! as AdminHubScreen).initialTab, 2);
    final chat = open('viaje_chat:v1:u1:conductor')! as TripChatScreen;
    expect(chat.tripId, 'v1');
    expect(chat.currentUserId, 'u1');
    expect(chat.otherPartyLabel, 'conductor');

    for (final payload in [null, '', 'desconocido', 'viaje_chat:v1']) {
      expect(open(payload), isNull, reason: '$payload');
    }

    appNavigatorKey.currentState!.popUntil((route) => route.isFirst);
  });
}
