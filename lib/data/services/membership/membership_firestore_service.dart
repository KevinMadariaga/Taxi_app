import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Membresía del conductor (`usuarios/{uid}`) y sus pagos
/// (`pagos_membresia`), del lado del administrador.
class MembershipFirestoreService {
  MembershipFirestoreService({
    FirebaseFirestore? firestore,
    FirebaseFunctions? functions,
  }) : _db = firestore ?? FirebaseFirestore.instance,
       _functions = functions;

  final FirebaseFirestore _db;
  final FirebaseFunctions? _functions;

  CollectionReference<Map<String, dynamic>> get _payments =>
      _db.collection('pagos_membresia');

  /// Activa o renueva y guarda el pago, todo o nada: sin red falla en vez de
  /// quedar en cola, y reintentar no cobra dos veces.
  ///
  /// Al conductor le avisa el servidor (`onMembresiaActivada`).
  Future<void> activate({
    required String driverId,
    required String driverName,
    required int days,
    required int amount,
    required String adminId,
    required bool wasRequested,
    DateTime? now,
  }) => _db.runTransaction((tx) async {
    final ref = _db.collection('usuarios').doc(driverId);
    final data = (await tx.get(ref)).data() ?? const {};
    // Otro administrador la aprobó con esta pantalla abierta.
    if (wasRequested && data['solicitudConductor'] != true) {
      throw const AppException('Otro administrador ya la aprobó.');
    }
    final start = now ?? DateTime.now();
    final current = data['membresiaVence'];
    final end = membershipEnd(
      days: days,
      now: start,
      currentEnd: data['membresia'] == 'activa' && current is Timestamp
          ? current.toDate()
          : null,
    );
    tx.update(ref, {
      'membresia': 'activa',
      'membresiaDias': days,
      'membresiaInicio': Timestamp.fromDate(start),
      'membresiaVence': Timestamp.fromDate(end),
      'servicioActivo': true,
      'solicitudConductor': false,
      // Ya revisado: queda en el pago.
      'comprobanteUrl': FieldValue.delete(),
      'comprobanteAt': FieldValue.delete(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    tx.set(_payments.doc(), {
      'conductorId': driverId,
      'conductorNombre': driverName,
      'dias': days,
      'valor': amount,
      'comprobanteUrl': '${data['comprobanteUrl'] ?? ''}',
      'vence': Timestamp.fromDate(end),
      'creadoPor': adminId,
      'creadoEn': FieldValue.serverTimestamp(),
    });
  });

  Future<void> revoke(String driverId) => _db.runTransaction(
    (tx) async => tx.update(_db.collection('usuarios').doc(driverId), {
      'membresia': '',
      'servicioActivo': false,
      'updatedAt': FieldValue.serverTimestamp(),
    }),
  );

  /// Del más reciente al más viejo.
  Stream<List<MembershipPayment>> watchPaymentsSince(DateTime since) =>
      _payments
          .where('creadoEn', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
          .orderBy('creadoEn', descending: true)
          .snapshots()
          .map(_parseAll);

  /// Sin orden: ordenarlos aquí pediría un índice compuesto.
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) => _payments
      .where('conductorId', isEqualTo: driverId)
      .snapshots()
      .map(_parseAll);

  static List<MembershipPayment> _parseAll(
    QuerySnapshot<Map<String, dynamic>> snap,
  ) => [
    for (final doc in snap.docs)
      if (doc.data() case final data)
        MembershipPayment(
          id: doc.id,
          driverId: '${data['conductorId'] ?? ''}',
          driverName: '${data['conductorNombre'] ?? ''}',
          days: (data['dias'] as num?)?.toInt() ?? 0,
          amount: (data['valor'] as num?)?.toInt() ?? 0,
          receiptUrl: '${data['comprobanteUrl'] ?? ''}',
          paidAt: (data['creadoEn'] as Timestamp?)?.toDate(),
        ),
  ];

  /// Cuántos avisos salieron.
  Future<int> remind(List<String> driverIds) async {
    try {
      final result = await (_functions ?? FirebaseFunctions.instance)
          .httpsCallable('recordarMembresias')
          .call<Object?>({'uids': driverIds})
          .timeout(const Duration(seconds: 30));
      return ((result.data as Map?)?['enviados'] as num?)?.toInt() ?? 0;
    } on FirebaseFunctionsException catch (e) {
      // El límite por hora trae su propio mensaje; los demás son técnicos.
      if (e.code != 'resource-exhausted') rethrow;
      throw AppException(e.message ?? 'Intenta de nuevo en un rato.');
    }
  }
}
