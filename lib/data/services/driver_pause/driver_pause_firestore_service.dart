import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';

/// `sanciones_conductores/{uid}`: solo la escribe el servidor.
class DriverPauseFirestoreService {
  DriverPauseFirestoreService({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  DocumentReference<Map<String, dynamic>> _ref(String uid) =>
      (_firestore ?? FirebaseFirestore.instance)
          .collection('sanciones_conductores')
          .doc(uid);

  Stream<DriverPause> watch(String uid) =>
      _ref(uid).snapshots().map((doc) => parse(doc.data()));

  Future<DriverPause> get(String uid) async =>
      parse((await _ref(uid).get()).data());

  /// `cancelaciones` llega en milisegundos.
  static DriverPause parse(Map<String, dynamic>? data) {
    final until = data?['bloqueadoHasta'];
    final list = data?['cancelaciones'];
    return DriverPause(
      until: until is Timestamp ? until.toDate() : null,
      cancellations: [
        if (list is List)
          for (final t in list)
            if (t is num) DateTime.fromMillisecondsSinceEpoch(t.toInt()),
      ],
    );
  }
}
