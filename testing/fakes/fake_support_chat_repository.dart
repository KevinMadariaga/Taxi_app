import 'dart:async';

import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [SupportChatRepository] en memoria.
class FakeSupportChatRepository implements SupportChatRepository {
  final _messages = StreamController<List<ChatMessage>>.broadcast();

  void emit(List<ChatMessage> messages) => _messages.add(messages);
  void breakConnection() => _messages.addError(Exception('cortado'));

  /// `true` = nada se puede guardar.
  bool fail = false;
  DateTime? start;
  final sent = <({String text, String name, bool isDriver})>[];
  int openScreens = 0;

  static const _error = AppException('Revisa tu conexión.');

  @override
  Stream<List<ChatMessage>> watch(String userId) => _messages.stream;

  @override
  Future<Result<DateTime?>> conversationStart(String userId) async =>
      Result.ok(start);

  @override
  Future<Result<DateTime?>> restart(String userId) async =>
      fail ? const Result.error(_error) : Result.ok(start = DateTime.now());

  @override
  Future<Result<void>> send({
    required String userId,
    required String userName,
    required bool isDriver,
    required String text,
  }) async {
    if (fail) return const Result.error(_error);
    sent.add((text: text, name: userName, isDriver: isDriver));
    return const Result.ok(null);
  }

  @override
  void opened(String userId) => openScreens++;

  @override
  void closed() => openScreens--;

  /// De quién se están avisando las respuestas; `null` si de nadie.
  String? watching;

  @override
  void watchReplies(String userId) => watching = userId;

  @override
  void stopWatchingReplies() => watching = null;

  final conversations = StreamController<List<SupportChatSummary>>.broadcast();

  @override
  Stream<List<SupportChatSummary>> watchConversations() => conversations.stream;

  /// Conversaciones que soporte abrió.
  final readBySupport = <String>[];

  @override
  void markReadBySupport(String userId) => readBySupport.add(userId);

  final replies = <({String userId, String text})>[];

  @override
  Future<Result<void>> reply({
    required String userId,
    required String text,
  }) async {
    if (fail) return const Result.error(_error);
    replies.add((userId: userId, text: text));
    return const Result.ok(null);
  }
}
