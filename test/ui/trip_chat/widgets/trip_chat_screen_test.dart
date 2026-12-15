import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';

void main() {
  testWidgets('desde la notificación: carga, envía y al salir libera todo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(tester.view.reset);
    final chats = FakeTripChatRepository();
    final alerts = FakeTripAlertsRepository();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<TripChatRepository>.value(value: chats),
          Provider<TripAlertsRepository>.value(value: alerts),
        ],
        child: const MaterialApp(
          home: TripChatScreen(
            tripId: 'v1',
            currentUserId: 'u1',
            otherPartyLabel: 'conductor',
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Escríbele al conductor'), findsOneWidget);
    expect(alerts.openChats, ['v1']);

    chats.emit(const [
      ChatMessage(id: '1', senderId: 'c1', text: 'Estoy afuera'),
      ChatMessage(id: '2', senderId: 'u1', text: 'Voy', readBy: {'u1', 'c1'}),
    ]);
    await tester.pump();
    await tester.pump();
    expect(find.text('Estoy afuera'), findsOneWidget);
    expect(find.byIcon(Icons.done_all), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Ya bajo');
    await tester.tap(find.byTooltip('Enviar'));
    await tester.pumpAndSettle();
    expect(chats.sent, ['Ya bajo']);

    await tester.pumpWidget(const SizedBox());
    expect(alerts.openChats, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
