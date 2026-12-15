import 'package:taxi_app/domain/models/chat_message.dart';
import 'package:taxi_app/utils/result.dart';

/// Chat entre el cliente y el conductor durante el viaje.
abstract class TripChatRepository {
  /// Del más viejo al más nuevo, en vivo.
  Stream<List<ChatMessage>> watch(String tripId);

  Future<Result<void>> send(
    String tripId, {
    required String senderId,
    required String text,
  });

  Future<Result<void>> markRead(
    String tripId, {
    required Iterable<String> messageIds,
    required String userId,
  });
}
