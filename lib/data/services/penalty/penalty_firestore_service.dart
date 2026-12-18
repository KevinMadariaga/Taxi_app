import 'package:cloud_firestore/cloud_firestore.dart';

/// `penalizaciones/{uid}`: solo la escribe el servidor.
class PenaltyFirestoreService {
  PenaltyFirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  Future<Map<String, dynamic>> get(String uid) async =>
      (await (_firestore ?? FirebaseFirestore.instance)
              .collection('penalizaciones')
              .doc(uid)
              .get())
          .data() ??
      const {};

  Stream<Map<String, dynamic>> watch(String uid) =>
      (_firestore ?? FirebaseFirestore.instance)
          .collection('penalizaciones')
          .doc(uid)
          .snapshots()
          .map((doc) => doc.data() ?? const {});
}
