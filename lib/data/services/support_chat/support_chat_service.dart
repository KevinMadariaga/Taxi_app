import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';

/// Chat con soporte: `soporte_chats/{uid}` y sus `mensajes`. Lo usan el
/// usuario y el administrador.
class SupportChatService {
  SupportChatService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _chat(String userId) =>
      _db.collection('soporte_chats').doc(userId);

  CollectionReference<Map<String, dynamic>> _messages(String userId) =>
      _chat(userId).collection('mensajes');

  /// Quien escribe es [ChatMessage.senderId]: el uid del usuario, o vacío si
  /// es soporte.
  Stream<List<ChatMessage>> watch(String userId) => _messages(userId)
      .orderBy('creadoEn')
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs) _parse(doc.id, doc.data(), userId),
        ],
      );

  static ChatMessage _parse(
    String id,
    Map<String, dynamic> data,
    String userId,
  ) {
    final sentAt = data['creadoEn'];
    return ChatMessage(
      id: id,
      senderId: data['esAdmin'] == true ? '' : userId,
      text: '${data['texto'] ?? ''}',
      sentAt: sentAt is Timestamp ? sentAt.toDate() : null,
    );
  }

  /// Desde cuándo mostrarle mensajes al usuario (`null` = todos).
  Future<DateTime?> conversationStart(String userId) async {
    final date = (await _chat(userId).get()).data()?['inicioConversacion'];
    return date is Timestamp ? date.toDate() : null;
  }

  /// Empieza otra conversación sin borrar mensajes: las reglas no lo
  /// permiten (son el registro de soporte). Devuelve la marca con la hora del
  /// servidor, la misma con la que se sellan los mensajes.
  Future<DateTime?> restart(String userId) async {
    await _chat(userId).set({
      'inicioConversacion': FieldValue.serverTimestamp(),
      'ultimoMensaje': '',
      'hayMensajesNuevosAdmin': false,
      'ultimoMensajeAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    return conversationStart(userId);
  }

  /// Del usuario. El aviso a los administradores lo manda una función al ver
  /// el mensaje.
  Future<void> send({
    required String userId,
    required String userName,
    required String userType,
    required String text,
  }) => _write(
    userId,
    text,
    fromSupport: false,
    chat: {'userId': userId, 'userName': userName, 'userType': userType},
  );

  /// De soporte. No toca nombre ni tipo: antes los pisaba con "usuario".
  Future<void> reply({required String userId, required String text}) =>
      _write(userId, text, fromSupport: true);

  Future<void> _write(
    String userId,
    String text, {
    required bool fromSupport,
    Map<String, Object?> chat = const {},
  }) {
    final batch = _db.batch()
      ..set(_messages(userId).doc(), {
        'texto': text.trim(),
        'esAdmin': fromSupport,
        'creadoEn': FieldValue.serverTimestamp(),
      })
      ..set(_chat(userId), {
        ...chat,
        'ultimoMensaje': text.trim(),
        'ultimoMensajeAt': FieldValue.serverTimestamp(),
        'hayMensajesNuevosAdmin': !fromSupport,
      }, SetOptions(merge: true));
    return batch.commit();
  }

  /// Todas las conversaciones, la más reciente primero.
  Stream<List<SupportChatSummary>> watchConversations() => _db
      .collection('soporte_chats')
      .orderBy('ultimoMensajeAt', descending: true)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) parseSummary(d.id, d.data())]);

  static SupportChatSummary parseSummary(String id, Map<String, dynamic> data) {
    final at = data['ultimoMensajeAt'];
    return SupportChatSummary(
      userId: '${data['userId'] ?? id}',
      userName: '${data['userName'] ?? ''}'.trim(),
      isDriver: data['userType'] == 'conductor',
      lastMessage: '${data['ultimoMensaje'] ?? ''}',
      lastMessageAt: at is Timestamp ? at.toDate() : null,
      unread: data['hayMensajesNuevosAdmin'] == true,
    );
  }

  /// `set` con merge y no `update`: falla si el chat todavía no existe.
  Future<void> markReadBySupport(String userId) => _chat(
    userId,
  ).set({'hayMensajesNuevosAdmin': false}, SetOptions(merge: true));

  /// Con el chat abierto no suenan sus avisos, y los que ya estaban en el
  /// teléfono se quitan: el local (id fijo) y el del push (por su clave).
  void opened(String userId) {
    SupportAlertsService.instance.chatOpened();
    final key = claveNotificacion('soporte_chat_respuesta', userId);
    unawaited(LocalNotificationsService.instance.cancel(900001));
    unawaited(
      LocalNotificationsService.instance.cancel(idNotificacion(key), tag: key),
    );
  }

  void closed() => SupportAlertsService.instance.chatClosed();

  void watchReplies(String userId) =>
      SupportAlertsService.instance.watchReplies(userId);

  void stopWatchingReplies() =>
      SupportAlertsService.instance.stopWatchingReplies();
}
