import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';

/// `sanciones_conductores/{uid}`: la escribe el servidor y, para pausar a un
/// conductor, el administrador.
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

  /// En transacción: sin red falla en vez de aplicarse más tarde.
  Future<void> setUntil(
    String uid,
    DateTime until, {
    required String adminId,
  }) => (_firestore ?? FirebaseFirestore.instance).runTransaction(
    (tx) async => tx.set(_ref(uid), {
      'bloqueadoHasta': Timestamp.fromDate(until),
      'pausadoPor': adminId,
      'actualizadoEn': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true)),
  );

  /// `cancelaciones` llega en milisegundos.
  static DriverPause parse(Map<String, dynamic>? data) {
    final until = data?['bloqueadoHasta'];
    final list = data?['cancelaciones'];
    return DriverPause(
      until: until is Timestamp ? until.toDate() : null,
      byAdmin: '${data?['pausadoPor'] ?? ''}'.isNotEmpty,
      cancellations: [
        if (list is List)
          for (final t in list)
            if (t is num) DateTime.fromMillisecondsSinceEpoch(t.toInt()),
      ],
    );
  }
}
