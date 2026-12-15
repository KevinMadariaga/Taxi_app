import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';

/// Chat del viaje, el mismo para cliente y conductor. Vive con la pantalla del
/// viaje (avisa y cuenta los no leídos) y la del chat lo reutiliza: dos a la
/// vez duplicaban la notificación de cada mensaje.
class TripChatViewModel extends ChangeNotifier {
  TripChatViewModel({
    required this.tripId,
    required this.currentUserId,
    required this.otherPartyLabel,
    required TripChatRepository chats,
    required TripAlertsRepository alerts,
  }) : _chats = chats,
       _alerts = alerts;

  final String tripId;
  final String currentUserId;

  /// "conductor" o "cliente": con quién habla, para los textos.
  final String otherPartyLabel;

  final TripChatRepository _chats;
  final TripAlertsRepository _alerts;

  List<ChatMessage> messages = const [];
  int unreadCount = 0;

  StreamSubscription<List<ChatMessage>>? _sub;
  bool _loaded = false;
  bool _open = false;
  bool _disposed = false;

  void init() {
    _sub?.cancel();
    _sub = _chats
        .watch(tripId)
        .listen(
          _onMessages,
          // Sin esto, si la lectura se corta el chat enmudece sin rastro.
          onError: (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'trip_chat'),
        );
  }

  void _onMessages(List<ChatMessage> incoming) {
    if (_loaded && !_open) {
      final known = {for (final m in messages) m.id};
      final fresh = [
        for (final m in incoming)
          if (!known.contains(m.id) && m.senderId != currentUserId) m,
      ];
      // Un solo aviso por tanda: si no, el teléfono suena una vez por mensaje.
      if (fresh.isNotEmpty) {
        unawaited(
          _alerts.chatMessage(
            tripId: tripId,
            userId: currentUserId,
            from: otherPartyLabel,
            text: fresh.last.text,
            count: fresh.length,
          ),
        );
      }
    }
    _loaded = true;
    _update(incoming);
  }

  /// Con el chat a la vista no se avisa de lo que se está leyendo, ni por aquí
  /// ni por el push.
  void screenOpened() {
    _open = true;
    _alerts.chatOpened(tripId);
    unawaited(markAllAsRead());
  }

  void screenClosed() {
    _open = false;
    _alerts.chatClosed(tripId);
  }

  Future<void> send(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return;
    await _chats.send(tripId, senderId: currentUserId, text: clean);
    await markAllAsRead();
  }

  Future<void> markAllAsRead() async {
    final ids = {for (final m in messages.where(_isUnread)) m.id};
    if (ids.isEmpty) return;
    await _chats.markRead(tripId, messageIds: ids, userId: currentUserId);
    _update([
      for (final m in messages)
        ids.contains(m.id) ? m.markedReadBy(currentUserId) : m,
    ]);
  }

  bool _isUnread(ChatMessage m) =>
      m.senderId != currentUserId && !m.isReadBy(currentUserId);

  void _update(List<ChatMessage> next) {
    if (_disposed) return;
    messages = next;
    unreadCount = next.where(_isUnread).length;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    super.dispose();
  }
}
