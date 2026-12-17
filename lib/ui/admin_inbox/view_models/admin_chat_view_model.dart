import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/ui/support/view_models/support_chat_view_model.dart';
import 'package:taxi_app/utils/result.dart';

/// Conversación de un usuario con soporte, vista por el administrador.
class AdminChatViewModel extends ChangeNotifier {
  AdminChatViewModel({
    required this.userId,
    required SupportChatRepository chats,
    DateTime Function()? now,
  }) : _chats = chats,
       _now = now ?? DateTime.now {
    // Solo al abrir: lo que llegue con el teléfono bloqueado debe seguir
    // avisando.
    _chats.markReadBySupport(userId);
    listen();
    _clock = Timer.periodic(
      const Duration(seconds: 30),
      (_) => notifyListeners(),
    );
  }

  /// Lo mismo que espera el usuario antes de dar la sesión por terminada.
  static const idleLimit = SupportChatViewModel.idleLimit;

  final String userId;
  final SupportChatRepository _chats;
  final DateTime Function() _now;

  List<ChatMessage>? _messages;
  bool _broken = false;
  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _clock;

  /// Del más viejo al más nuevo; `null` mientras carga.
  List<ChatMessage>? get messages => _messages;
  bool get broken => _broken;

  /// El usuario escribió y lleva rato sin volver a escribir.
  bool get userIdle {
    final at = _messages?.where((m) => m.senderId == userId).lastOrNull?.sentAt;
    return at != null && _now().difference(at) >= idleLimit;
  }

  void listen() {
    _broken = false;
    _sub?.cancel();
    _sub = _chats
        .watch(userId)
        .listen(
          (messages) {
            _messages = messages;
            notifyListeners();
          },
          onError: (Object e, StackTrace st) {
            _broken = true;
            ErrorReporter.report(e, st, reason: 'chat de soporte (admin)');
            notifyListeners();
          },
        );
    notifyListeners();
  }

  Future<Result<void>> reply(String text) =>
      _chats.reply(userId: userId, text: text);

  @override
  void dispose() {
    _sub?.cancel();
    _clock?.cancel();
    super.dispose();
  }
}
