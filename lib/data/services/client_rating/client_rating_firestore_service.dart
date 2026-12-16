import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/client_rating.dart';

/// `calificaciones_clientes/{uid}`: solo la escribe la Cloud Function
/// `onCalificacionRegistrada`.
class ClientRatingFirestoreService {
  ClientRatingFirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  Future<ClientRating?> get(String clientId) async {
    final doc = await (_firestore ?? FirebaseFirestore.instance)
        .collection('calificaciones_clientes')
        .doc(clientId)
        .get();
    final count = (doc.data()?['total'] as num?)?.toInt() ?? 0;
    if (count <= 0) return null;
    return ClientRating(
      average: (doc.data()?['promedio'] as num?)?.toDouble() ?? 0,
      count: count,
    );
  }
}
