import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

void main() {
  test('hoy en Colombia: las 11 pm del 12 siguen siendo el 12', () {
    // 2026-10-13 04:30 UTC = 2026-10-12 23:30 en Colombia.
    expect(
      todayInColombia(DateTime.utc(2026, 10, 13, 4, 30)),
      DateTime(2026, 10, 12),
    );
    expect(dayKey(DateTime(2026, 3, 5)), '2026-03-05');
  });

  test('fillDays rellena con ceros y deja el más viejo primero', () {
    final days = fillDays(
      [DayStats(day: DateTime(2026, 10, 10), created: 4)],
      today: DateTime(2026, 10, 12),
      n: 3,
    );
    expect(days.map((d) => d.day.day), [10, 11, 12]);
    expect(days.map((d) => d.created), [4, 0, 0]);
  });

  test('en curso y tasa de completado', () {
    final d = DayStats(
      day: DateTime(2026),
      created: 10,
      completed: 6,
      cancelled: 2,
      unanswered: 1,
    );
    expect(d.inProgress, 1);
    expect(d.completionRate, 0.6);
  });
}
