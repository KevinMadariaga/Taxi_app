import 'package:taxi_app/data/repositories/stats/stats_repository.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

/// [StatsRepository] en memoria.
class FakeStatsRepository implements StatsRepository {
  FakeStatsRepository([this.data = const []]);

  final List<DayStats> data;

  /// `true` = la lectura falla.
  bool fail = false;
  final requested = <int>[];

  @override
  Stream<List<DayStats>> watchLastDays(int days) {
    requested.add(days);
    if (fail) return Stream.error(Exception('sin permiso'));
    return Stream.value(fillDays(data, today: todayInColombia(), n: days));
  }
}
