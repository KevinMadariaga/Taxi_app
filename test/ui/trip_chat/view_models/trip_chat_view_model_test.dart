import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';

void main() {
  late FakeTripChatRepository chats;
  late FakeTripAlertsRepository alerts;
  late TripChatViewModel vm;

  ChatMessage theirs(String id) =>
      ChatMessage(id: id, senderId: 'c1', text: 'texto $id');
  const mine = ChatMessage(id: 'm', senderId: 'u1', text: 'hola');

  setUp(() {
    chats = FakeTripChatRepository();
    alerts = FakeTripAlertsRepository();
    vm = TripChatViewModel(
      tripId: 'v1',
      currentUserId: 'u1',
      otherPartyLabel: 'conductor',
      chats: chats,
      alerts: alerts,
    )..init();
    addTearDown(vm.dispose);
  });

  Future<void> receive(List<ChatMessage> messages) async {
    chats.emit(messages);
    await pumpEventQueue();
  }

  test('lo que ya había al abrir no avisa, pero cuenta', () async {
    await receive([theirs('1')]);
    expect(alerts.alerts, isEmpty);
    expect(vm.unreadCount, 1);
  });

  test('una tanda nueva avisa una sola vez; lo propio no avisa', () async {
    await receive([theirs('1')]);
    await receive([theirs('1'), theirs('2'), theirs('3'), mine]);
    expect(alerts.alerts, ['chat:2:texto 3']);
    expect(vm.unreadCount, 3);

    await receive([theirs('1'), theirs('2'), theirs('3'), mine]);
    expect(alerts.alerts, hasLength(1));
  });

  test('con el chat abierto no avisa y marca como leídos', () async {
    await receive([theirs('1'), mine]);
    vm.screenOpened();
    await pumpEventQueue();
    expect(alerts.openChats, ['v1']);
    expect(chats.read, ['1']);
    expect(vm.unreadCount, 0);

    await receive([theirs('1'), theirs('2')]);
    expect(alerts.alerts, isEmpty);
    expect(chats.read, ['1', '2'], reason: 'se lee al llegar, una vez');

    vm.screenClosed();
    expect(alerts.openChats, isEmpty);
    await receive([theirs('1'), theirs('2'), theirs('3')]);
    expect(alerts.alerts, ['chat:1:texto 3']);
  });

  test('envía sin espacios de más y nunca vacío', () async {
    await vm.send('  ');
    await vm.send(' ya bajo ');
    expect(chats.sent, ['ya bajo']);
  });

  test('con la app minimizada avisa, y al volver marca como leído', () async {
    await receive([theirs('1')]);
    vm.screenOpened();
    vm.paused();
    await receive([theirs('1'), theirs('2')]);
    expect(alerts.alerts, ['chat:1:texto 2']);
    expect(vm.lastUnread!.id, '2');
    vm.resumed();
    expect(chats.read, ['1', '2']);
    expect(vm.unreadCount, 0);
  });

  test('cambiar una pantalla del chat por otra no lo deja cerrado', () async {
    await receive([theirs('1')]);
    vm
      ..screenOpened()
      ..screenOpened()
      ..screenClosed();
    await receive([theirs('1'), theirs('2')]);
    expect(alerts.alerts, isEmpty);
    expect(vm.unreadCount, 0);
  });
}
