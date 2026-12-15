import 'package:cloud_firestore/cloud_firestore.dart';

/// Reportes de los usuarios (`reportes`), que revisa el administrador.
class ReportFirestoreService {
  ReportFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Future<void> reportDriver({
    required String tripId,
    required String clientId,
    required String driverName,
    required List<String> reasons,
    required String comment,
  }) => _db.collection('reportes').add({
    'tipo': 'problema_conductor',
    'solicitudId': tripId,
    'clienteId': clientId,
    'conductor': driverName,
    'motivos': reasons,
    'comentario': comment,
    'createdAt': FieldValue.serverTimestamp(),
    // Sin el campo, el contador del administrador no lo ve.
    'visto': false,
  });
}
