import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/trip_chat/trip_chat_firestore_service.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'trip_chat_repository.dart';

class TripChatRepositoryFirebase implements TripChatRepository {
  TripChatRepositoryFirebase({required TripChatFirestoreService service})
    : _service = service;

  final TripChatFirestoreService _service;

  Future<Result<void>> _run(
    String reason,
    Future<void> Function() action,
  ) async {
    try {
      return Result.ok(await action());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'trip_chat: $reason');
      return const Result.error(
        AppException('Revisa tu conexión e intenta de nuevo.'),
      );
    }
  }

  @override
  Stream<List<ChatMessage>> watch(String tripId) => _service.watch(tripId);

  @override
  Future<Result<void>> send(
    String tripId, {
    required String senderId,
    required String text,
  }) => _run(
    'enviar',
    () => _service.send(tripId, senderId: senderId, text: text),
  );

  @override
  Future<Result<void>> markRead(
    String tripId, {
    required Iterable<String> messageIds,
    required String userId,
  }) => _run(
    'leídos',
    // A la vez: sin red cada una espera a que vuelva, y en fila solo se
    // guardaba la primera.
    () => Future.wait([
      for (final id in messageIds)
        _service.markRead(tripId, messageId: id, userId: userId),
    ]),
  );
}
