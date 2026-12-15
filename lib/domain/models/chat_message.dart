/// Mensaje del chat del viaje.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    this.sentAt,
    this.readBy = const {},
  });

  final String id;
  final String senderId;
  final String text;

  /// `null` mientras el servidor no confirma el envío.
  final DateTime? sentAt;

  /// Quiénes ya lo leyeron (incluye al que lo envió).
  final Set<String> readBy;

  bool isReadBy(String userId) => readBy.contains(userId);

  bool get readByOther => readBy.any((id) => id != senderId);

  ChatMessage markedReadBy(String userId) => ChatMessage(
    id: id,
    senderId: senderId,
    text: text,
    sentAt: sentAt,
    readBy: {...readBy, userId},
  );
}
