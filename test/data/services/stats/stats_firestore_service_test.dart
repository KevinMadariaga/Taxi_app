import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/stats/stats_firestore_service.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

void main() {
  test('lee el día por su id y cuenta usuarios distintos', () {
    final d = StatsFirestoreService.parse('2026-10-12', {
      'creadas': 5,
      'completadas': 3,
      'clientes': ['a', 'b'],
      'porHora': {'08': 2, '17': 3},
    });
    expect(d.day, DateTime(2026, 10, 12));
    expect(d.created, 5);
    expect(d.uniqueClients, 2);
    expect(d.atHour(8), 2);
    expect(d.atHour(9), 0);
  });

  test('últimos días con ceros donde no hay documento', () async {
    final db = FakeFirebaseFirestore();
    final today = todayInColombia();
    await db.collection('estadisticas_diarias').doc(dayKey(today)).set({
      'creadas': 4,
    });
    final days = await StatsFirestoreService(
      firestore: db,
    ).watchLastDays(7).first;
    expect(days, hasLength(7));
    expect(days.last.created, 4);
    expect(days.first.created, 0);
  });
}
