import 'package:cloud_firestore/cloud_firestore.dart';

/// `penalizaciones/{uid}`: solo la escribe el servidor.
class PenaltyFirestoreService {
  PenaltyFirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  Stream<Map<String, dynamic>> watch(String uid) =>
      (_firestore ?? FirebaseFirestore.instance)
          .collection('penalizaciones')
          .doc(uid)
          .snapshots()
          .map((doc) => doc.data() ?? const {});
}
