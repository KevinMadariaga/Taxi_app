import 'dart:async';

import 'package:taxi_app/data/repositories/trip_chat/trip_chat_repository.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/utils/result.dart';

/// [TripChatRepository] en memoria.
class FakeTripChatRepository implements TripChatRepository {
  final _messages = StreamController<List<ChatMessage>>.broadcast();

  void emit(List<ChatMessage> messages) => _messages.add(messages);

  final sent = <String>[];
  final read = <String>[];

  @override
  Stream<List<ChatMessage>> watch(String tripId) => _messages.stream;

  @override
  Future<Result<void>> send(
    String tripId, {
    required String senderId,
    required String text,
  }) async {
    sent.add(text);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> markRead(
    String tripId, {
    required Iterable<String> messageIds,
    required String userId,
  }) async {
    read.addAll(messageIds);
    return const Result.ok(null);
  }
}
