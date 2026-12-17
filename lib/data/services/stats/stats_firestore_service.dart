import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

/// Lee `estadisticas_diarias/{AAAA-MM-DD}` (lo escriben las Cloud Functions
/// `estadisticasSolicitudCreada` y `estadisticasSolicitudEstado`).
class StatsFirestoreService {
  StatsFirestoreService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static int _n(Object? v) => v is num ? v.toInt() : 0;

  static DayStats parse(String id, Map<String, dynamic> d) {
    final p = id.split('-').map(int.tryParse).toList();
    final hours = d['porHora'];
    return DayStats(
      day: DateTime(p[0] ?? 2000, p[1] ?? 1, p[2] ?? 1),
      created: _n(d['creadas']),
      completed: _n(d['completadas']),
      cancelled: _n(d['canceladas']),
      unanswered: _n(d['sinRespuesta']),
      uniqueClients: d['clientes'] is List ? (d['clientes'] as List).length : 0,
      byHour: [
        for (var h = 0; h < 24; h++)
          hours is Map ? _n(hours[h.toString().padLeft(2, '0')]) : 0,
      ],
    );
  }

  /// Los últimos [days] días hasta hoy (el más viejo primero), en vivo.
  Stream<List<DayStats>> watchLastDays(int days) {
    final today = todayInColombia();
    final from = DateTime(today.year, today.month, today.day - (days - 1));
    // Por id (la fecha): sin índice compuesto y en orden cronológico.
    return _db
        .collection('estadisticas_diarias')
        .where(FieldPath.documentId, isGreaterThanOrEqualTo: dayKey(from))
        .snapshots()
        .map(
          (snap) => fillDays(
            [for (final d in snap.docs) parse(d.id, d.data())],
            today: today,
            n: days,
          ),
        );
  }
}
