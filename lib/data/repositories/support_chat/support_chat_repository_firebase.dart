import 'dart:async';

import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/support_chat/support_chat_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'support_chat_repository.dart';

class SupportChatRepositoryFirebase implements SupportChatRepository {
  SupportChatRepositoryFirebase({required SupportChatService service})
    : _service = service;

  final SupportChatService _service;

  Future<Result<T>> _run<T>(String reason, Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'support_chat: $reason');
      return const Result.error(
        AppException('Revisa tu conexión e inténtalo de nuevo.'),
      );
    }
  }

  @override
  Stream<List<ChatMessage>> watch(String userId) => _service.watch(userId);

  @override
  Future<Result<DateTime?>> conversationStart(String userId) =>
      _run('inicio', () => _service.conversationStart(userId));

  @override
  Future<Result<DateTime?>> restart(String userId) =>
      _run('reiniciar', () => _service.restart(userId));

  @override
  Future<Result<void>> send({
    required String userId,
    required String userName,
    required bool isDriver,
    required String text,
  }) => _run(
    'enviar',
    () => _service.send(
      userId: userId,
      userName: userName,
      userType: (isDriver ? UserRole.driver : UserRole.client).value,
      text: text,
    ),
  );

  @override
  void opened(String userId) => _service.opened(userId);

  @override
  void closed() => _service.closed();

  @override
  void watchReplies(String userId) => _service.watchReplies(userId);

  @override
  void stopWatchingReplies() => _service.stopWatchingReplies();

  @override
  Stream<List<SupportChatSummary>> watchConversations() =>
      _service.watchConversations();

  @override
  void markReadBySupport(String userId) => unawaited(
    _service
        .markReadBySupport(userId)
        .catchError(
          (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'support_chat: leído'),
        ),
  );

  @override
  Future<Result<void>> reply({required String userId, required String text}) =>
      _run('responder', () => _service.reply(userId: userId, text: text));
}
