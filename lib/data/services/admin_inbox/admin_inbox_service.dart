import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/trip_report.dart';

/// Reportes, mensajes y sugerencias para el administrador, y sus avisos en el
/// teléfono.
class AdminInboxService {
  AdminInboxService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  Stream<int> _count(Query<Map<String, dynamic>> query) =>
      query.snapshots().map((snap) => snap.docs.length);

  Stream<int> watchReports() =>
      _count(_db.collection('reportes').where('visto', isEqualTo: false));

  Stream<int> watchMessages() => _count(
    _db
        .collection('soporte_chats')
        .where('hayMensajesNuevosAdmin', isEqualTo: true),
  );

  Stream<int> watchSuggestions() =>
      _count(_db.collection('sugerencias').where('visto', isEqualTo: false));

  /// Del más nuevo al más viejo.
  Stream<List<TripReport>> watchReportList() => _db
      .collection('reportes')
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snap) => [for (final d in snap.docs) parseReport(d.id, d.data())]);

  Stream<List<AppSuggestion>> watchSuggestionList() => _db
      .collection('sugerencias')
      .orderBy('creadoEn', descending: true)
      .snapshots()
      .map(
        (snap) => [for (final d in snap.docs) parseSuggestion(d.id, d.data())],
      );

  Future<void> markReportSeen(String id) =>
      _db.collection('reportes').doc(id).update({'visto': true});

  Future<void> markSuggestionSeen(String id) =>
      _db.collection('sugerencias').doc(id).update({'visto': true});

  /// Los del cliente traen `conductor`, `motivos` y `comentario`; los que
  /// mandaban los conductores (`rol: conductor`), `tipo` y `descripcion`.
  static TripReport parseReport(String id, Map<String, dynamic> data) {
    final fromDriver = data['rol'] == 'conductor';
    final reasons = data['motivos'];
    final date = data['createdAt'];
    return TripReport(
      id: id,
      fromDriver: fromDriver,
      driverName: fromDriver ? '' : '${data['conductor'] ?? ''}'.trim(),
      reasons: reasons is List
          ? [for (final r in reasons) '$r']
          : [
              if (fromDriver && '${data['tipo'] ?? ''}'.isNotEmpty)
                '${data['tipo']}',
            ],
      comment: '${data['comentario'] ?? data['descripcion'] ?? ''}'.trim(),
      createdAt: date is Timestamp ? date.toDate() : null,
      seen: data['visto'] == true,
    );
  }

  static AppSuggestion parseSuggestion(String id, Map<String, dynamic> data) {
    final date = data['creadoEn'];
    return AppSuggestion(
      id: id,
      fromDriver: data['tipo'] == 'conductor',
      message: '${data['mensaje'] ?? ''}'.trim(),
      stars: (data['estrellas'] as num?)?.toInt() ?? 0,
      createdAt: date is Timestamp ? date.toDate() : null,
      seen: data['visto'] == true,
    );
  }

  Future<void> startAlerts() => SupportAlertsService.instance.watchAdmin();

  void stopAlerts() => SupportAlertsService.instance.stopWatchingAdmin();
}
