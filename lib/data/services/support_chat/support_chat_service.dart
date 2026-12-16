import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/core/services/notificacion_servicio.dart';
import 'package:taxi_app/core/services/soporte_chat_service.dart';
import 'package:taxi_app/core/services/soporte_notification_service.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/domain/models/chat_message.dart';

/// Chat con soporte visto por el usuario: `soporte_chats/{uid}/mensajes`.
// ponytail: lee y escribe con SoporteChatService (legacy), el mismo del panel
// del administrador; se unen al migrar ese panel.
class SupportChatService {
  SupportChatService({SoporteChatService? chat})
    : _chat = chat ?? SoporteChatService();

  final SoporteChatService _chat;

  /// Quien escribe es [ChatMessage.senderId]: el uid del usuario, o vacío si
  /// es soporte.
  Stream<List<ChatMessage>> watch(String userId) => _chat
      .watchMensajes(userId)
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

  Future<DateTime?> conversationStart(String userId) =>
      _chat.inicioConversacion(userId);

  Future<DateTime?> restart(String userId) => _chat.resetearChat(userId);

  Future<void> send({
    required String userId,
    required String userName,
    required String userType,
    required String text,
  }) => _chat.sendMensaje(
    userId: userId,
    userName: userName,
    userType: userType,
    texto: text,
    esAdmin: false,
  );

  /// Con el chat abierto no suenan sus avisos, y los que ya estaban en el
  /// teléfono se quitan: el local (id fijo) y el del push (por su clave).
  void opened(String userId) {
    SoporteNotificationService.instance.chatUsuarioAbierto++;
    final key = claveNotificacion('soporte_chat_respuesta', userId);
    unawaited(NotificacionesServicio.instance.cancel(900001));
    unawaited(
      NotificacionesServicio.instance.cancel(idNotificacion(key), tag: key),
    );
  }

  void closed() => SoporteNotificationService.instance.chatUsuarioAbierto--;
}
