import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';

/// Pagos de membresía ya registrados (`pagos_membresia`), solo para
/// consultarlos (spec 001 RF-45). La membresía ya no se activa desde la app.
class MembershipFirestoreService {
  MembershipFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Sin orden: ordenarlos aquí pediría un índice compuesto.
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) => _db
      .collection('pagos_membresia')
      .where('conductorId', isEqualTo: driverId)
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            if (doc.data() case final data)
              MembershipPayment(
                id: doc.id,
                days: (data['dias'] as num?)?.toInt() ?? 0,
                amount: (data['valor'] as num?)?.toInt() ?? 0,
                receiptUrl: '${data['comprobanteUrl'] ?? ''}',
                paidAt: (data['creadoEn'] as Timestamp?)?.toDate(),
              ),
        ],
      );
}
