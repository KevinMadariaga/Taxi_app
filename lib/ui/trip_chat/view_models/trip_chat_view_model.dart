import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/utils/result.dart';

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

  /// Pantallas del chat abiertas: al cambiar una por otra, la vieja se cierra
  /// después de abrirse la nueva.
  int _screens = 0;
  bool _paused = false;

  /// Lo que quedó escrito sin enviar.
  String draft = '';

  /// La lectura se cortó: no vuelve sola.
  bool _broken = false;

  /// Ya enviados como leídos, para no repetirlos con cada cambio que llegue
  /// antes de que se guarden.
  final _marked = <String>{};
  bool _disposed = false;

  ChatMessage? get lastUnread {
    final unread = messages.where(_isUnread);
    return unread.isEmpty ? null : unread.last;
  }

  void init() {
    _broken = false;
    _sub?.cancel();
    _sub = _chats
        .watch(tripId)
        .listen(
          _onMessages,
          // Sin esto, si la lectura se corta el chat enmudece sin rastro.
          onError: (Object e, StackTrace st) {
            _broken = true;
            ErrorReporter.report(e, st, reason: 'trip_chat');
          },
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
    // Con el chat a la vista se leen al llegar: si no, al otro nunca le salía
    // que su mensaje se leyó.
    if (_open) unawaited(markAllAsRead());
  }

  /// Con el chat a la vista no se avisa de lo que se está leyendo, ni por aquí
  /// ni por el push.
  void screenOpened() {
    _screens++;
    _alerts.chatOpened(tripId);
    resumed();
  }

  /// La app volvió a primer plano con el chat abierto.
  void resumed() {
    _paused = false;
    if (_broken) init();
    unawaited(markAllAsRead());
  }

  /// Con la app minimizada nadie está leyendo: se vuelve a avisar.
  void paused() => _paused = true;

  bool get _open => _screens > 0 && !_paused;

  void screenClosed() {
    _screens--;
    _alerts.chatClosed(tripId);
  }

  /// Sin red no termina hasta que vuelva: el mensaje ya se ve en la lista con
  /// el reloj de "enviando". El error trae un mensaje para mostrar.
  Future<Result<void>> send(String text) async {
    final clean = text.trim();
    if (clean.isEmpty) return const Result.ok(null);
    unawaited(markAllAsRead());
    return _chats.send(tripId, senderId: currentUserId, text: clean);
  }

  Future<void> markAllAsRead() async {
    final ids = {
      for (final m in messages.where(_isUnread))
        if (!_marked.contains(m.id)) m.id,
    };
    if (ids.isEmpty) return;
    _marked.addAll(ids);
    _update(messages);
    final result = await _chats.markRead(
      tripId,
      messageIds: ids,
      userId: currentUserId,
    );
    // Se reintenta con el próximo mensaje o al volver a abrir.
    if (result is Error) _marked.removeAll(ids);
  }

  bool _isUnread(ChatMessage m) =>
      m.senderId != currentUserId &&
      !m.isReadBy(currentUserId) &&
      !_marked.contains(m.id);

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
