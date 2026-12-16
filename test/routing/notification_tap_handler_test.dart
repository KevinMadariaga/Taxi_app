import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/features/phone_auth/screens/admin_hub_screen.dart';
import 'package:taxi_app/routing/notification_tap_handler.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

import '../../testing/fakes/fake_session_repository.dart';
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

  testWidgets('tocar un push abre su pantalla sin sacar a nadie de un viaje', (
    tester,
  ) async {
    final session = FakeSessionRepository()..activeTrip = 'v1';
    await tester.pumpWidget(
      Provider<SessionRepository>.value(
        value: session,
        child: MaterialApp(
          navigatorKey: appNavigatorKey,
          home: const Text('inicio'),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => Text('${settings.name} ${settings.arguments}'),
          ),
        ),
      ),
    );
    final nav = appNavigatorKey.currentState!;
    Future<void> tap(Map<String, dynamic> data) async {
      handlePushTap(data);
      await tester.pumpAndSettle();
    }

    for (final (type, tab) in [
      ('reporte', 0),
      ('emergencia', 0),
      ('soporte_chat', 1),
      ('sugerencia', 2),
    ]) {
      await tap({'type': type});
      expect(find.text('${RutasApp.adminHub} {initialTab: $tab}'), findsOne);
      nav.pop();
      await tester.pumpAndSettle();
    }

    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('viaje')));
    await tester.pumpAndSettle();
    for (final type in ['trip_status_change', 'contraoferta', null]) {
      await tap({'type': type});
      expect(find.text('viaje'), findsOne, reason: '$type');
    }
    for (final type in ['nueva_solicitud', 'membresia_por_vencer']) {
      await tap({'type': type});
      expect(find.text('viaje'), findsOne, reason: type);
    }
    session.activeTrip = null;
    await tap({'type': 'nueva_solicitud'});
    expect(find.text('inicio'), findsOne);

    await tap({'type': 'membresia_activada'});
    expect(
      find.text('${RutasApp.conductorInicio} {mostrarBienvenida: true}'),
      findsOne,
    );
  });
}
