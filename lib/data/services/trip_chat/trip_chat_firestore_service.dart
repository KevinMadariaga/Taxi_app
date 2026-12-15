import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/chat_message.dart';

/// Mensajes del viaje: `solicitudes/{id}/mensajes`.
class TripChatFirestoreService {
  TripChatFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> _messages(String tripId) =>
      _db.collection('solicitudes').doc(tripId).collection('mensajes');

  Stream<List<ChatMessage>> watch(String tripId) => _messages(tripId)
      .orderBy('timestamp', descending: false)
      .snapshots()
      .map((snap) => [for (final doc in snap.docs) _parse(doc.id, doc.data())]);

  Future<void> send(
    String tripId, {
    required String senderId,
    required String text,
  }) => _messages(tripId).add({
    'senderId': senderId,
    'texto': text,
    'timestamp': FieldValue.serverTimestamp(),
    'readBy': {senderId: true},
  });

  Future<void> markRead(
    String tripId, {
    required String messageId,
    required String userId,
  }) => _messages(tripId).doc(messageId).update({'readBy.$userId': true});

  static ChatMessage _parse(String id, Map<String, dynamic> data) {
    final sentAt = data['timestamp'];
    final readBy = data['readBy'];
    return ChatMessage(
      id: id,
      senderId: (data['senderId'] ?? '').toString(),
      text: (data['texto'] ?? '').toString(),
      sentAt: sentAt is Timestamp ? sentAt.toDate() : null,
      readBy: {
        if (readBy is Map)
          for (final e in readBy.entries)
            if (e.value == true) e.key.toString(),
      },
    );
  }
}
