import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/support_chat/support_chat_service.dart';

void main() {
  late FakeFirebaseFirestore db;
  late SupportChatService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = SupportChatService(firestore: db);
  });

  Future<Map<String, dynamic>> chat(String uid) async =>
      (await db.collection('soporte_chats').doc(uid).get()).data()!;

  // Crashlytics: "permission-denied" en writeBatchCommit. "Nueva
  // conversación" borraba los mensajes y las reglas no lo permiten.
  test('nueva conversación no borra mensajes: marca el inicio', () async {
    await service.send(
      userId: 'u1',
      userName: 'Ana',
      userType: 'cliente',
      text: 'hola',
    );

    final start = await service.restart('u1');

    final messages = await db
        .collection('soporte_chats')
        .doc('u1')
        .collection('mensajes')
        .get();
    expect(messages.docs, hasLength(1), reason: 'el historial se conserva');
    expect(start, isNotNull);
    expect(await service.conversationStart('u1'), start);
  });

  test('el usuario escribe: queda sin leer para soporte', () async {
    await service.send(
      userId: 'u1',
      userName: 'Ana',
      userType: 'conductor',
      text: ' hola ',
    );

    final data = await chat('u1');
    expect(data['hayMensajesNuevosAdmin'], isTrue);
    expect(data['ultimoMensaje'], 'hola');
    expect(data['userType'], 'conductor');

    final list = await service.watchConversations().first;
    expect(list.single.userId, 'u1');
    expect(list.single.isDriver, isTrue);
    expect(list.single.unread, isTrue);
  });

  test('soporte responde sin pisar nombre ni tipo', () async {
    await service.send(
      userId: 'u1',
      userName: 'Ana',
      userType: 'conductor',
      text: 'hola',
    );

    await service.reply(userId: 'u1', text: 'Con gusto');

    final data = await chat('u1');
    expect(data['userName'], 'Ana');
    expect(data['userType'], 'conductor');
    expect(data['hayMensajesNuevosAdmin'], isFalse);
    final messages = await service.watch('u1').first;
    expect(messages.last.text, 'Con gusto');
    expect(messages.last.senderId, isEmpty, reason: 'es de soporte');
  });

  test('leído por soporte, aunque el chat no exista', () async {
    await service.markReadBySupport('nuevo');
    expect((await chat('nuevo'))['hayMensajesNuevosAdmin'], isFalse);
  });

  test('chat viejo sin datos se lee igual', () {
    final summary = SupportChatService.parseSummary('u9', {
      'ultimoMensajeAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
    });
    expect(summary.userId, 'u9');
    expect(summary.displayName, 'Usuario');
    expect(summary.isDriver, isFalse);
  });
}
