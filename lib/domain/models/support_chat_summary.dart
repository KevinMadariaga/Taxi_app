/// Una conversación con soporte (`soporte_chats/{uid}`), en la lista del
/// administrador.
class SupportChatSummary {
  const SupportChatSummary({
    required this.userId,
    this.userName = '',
    this.isDriver = false,
    this.lastMessage = '',
    this.lastMessageAt,
    this.unread = false,
  });

  final String userId;
  final String userName;
  final bool isDriver;
  final String lastMessage;
  final DateTime? lastMessageAt;

  /// El usuario escribió y soporte no lo ha leído.
  final bool unread;

  String get displayName => userName.isEmpty ? 'Usuario' : userName;
}
