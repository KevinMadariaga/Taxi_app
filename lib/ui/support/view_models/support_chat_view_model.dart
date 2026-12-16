import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Chat del usuario con soporte.
class SupportChatViewModel extends ChangeNotifier {
  SupportChatViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SupportChatRepository chats,
    bool? isDriver,
    DateTime Function()? now,
  }) : _users = users,
       _chats = chats,
       _isDriver = isDriver,
       _now = now ?? DateTime.now,
       userId = auth.currentUserId {
    final identity = auth.currentIdentity;
    // Mientras llega el nombre del perfil.
    _name = identity?.displayName ?? identity?.email ?? 'Usuario';
    restart = Command0(_restart)..addListener(_notify);
    final uid = userId;
    if (uid == null) return;
    _chats.opened(uid);
    listen();
    unawaited(_loadStart(uid));
    unawaited(_loadUser(uid));
    _clock = Timer.periodic(const Duration(seconds: 30), (_) => _notify());
  }

  /// Sin mensajes de nadie por este tiempo se ofrece empezar de nuevo.
  static const _idleLimit = Duration(minutes: 10);

  /// `null` = sin sesión.
  final String? userId;
  final UserRepository _users;
  final SupportChatRepository _chats;
  final DateTime Function() _now;

  late final Command0<void> restart;

  /// `null` (abierto desde una notificación) hasta leer el perfil.
  bool? _isDriver;
  late String _name;
  DateTime? _start;
  bool _startLoaded = false;
  List<ChatMessage>? _all;

  bool _broken = false;

  /// La lectura se cortó: no vuelve sola.
  bool get broken => _broken;

  bool get loading => !_startLoaded || _all == null;

  StreamSubscription<List<ChatMessage>>? _sub;
  Timer? _clock;

  /// Los de la conversación actual. Uno recién enviado, aún sin hora del
  /// servidor, también.
  List<ChatMessage> get messages {
    final start = _start;
    return [
      for (final m in _all ?? const <ChatMessage>[])
        if (start == null || !(m.sentAt?.isBefore(start) ?? false)) m,
    ];
  }

  /// Nadie ha escrito hace rato. Si el usuario no ha preguntado nada, no hay
  /// espera.
  bool get expired {
    final current = messages;
    if (!current.any((m) => m.senderId == userId)) return false;
    final last = current.last.sentAt;
    return last != null && _now().difference(last) >= _idleLimit;
  }

  void listen() {
    final uid = userId;
    if (uid == null) return;
    _broken = false;
    _sub?.cancel();
    _sub = _chats
        .watch(uid)
        .listen(
          (messages) {
            _all = messages;
            _notify();
          },
          onError: (Object e, StackTrace st) {
            _broken = true;
            ErrorReporter.report(e, st, reason: 'support_chat');
            _notify();
          },
        );
    _notify();
  }

  Future<void> _loadStart(String uid) async {
    if (await _chats.conversationStart(uid) case Ok(:final value)) {
      _start = value;
    }
    _startLoaded = true;
    _notify();
  }

  Future<void> _loadUser(String uid) async {
    if (await _users.getUser(uid) case Ok(value: final user?)) {
      final name = '${user.firstName} ${user.lastName}'.trim();
      if (name.isNotEmpty) _name = name;
      _isDriver ??= user.role == UserRole.driver;
    }
  }

  Future<Result<void>> send(String text) => _chats.send(
    userId: userId!,
    userName: _name,
    isDriver: _isDriver ?? false,
    text: text,
  );

  Future<Result<void>> _restart() async {
    final result = await _chats.restart(userId!);
    switch (result) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        _start = value ?? _now();
        return const Result.ok(null);
    }
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    if (userId != null) _chats.closed();
    restart.removeListener(_notify);
    _sub?.cancel();
    _clock?.cancel();
    super.dispose();
  }
}
