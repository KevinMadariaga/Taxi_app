import 'package:taxi_app/data/services/stats/stats_firestore_service.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

import 'stats_repository.dart';

class StatsRepositoryFirebase implements StatsRepository {
  StatsRepositoryFirebase(this._service);

  final StatsFirestoreService _service;

  @override
  Stream<List<DayStats>> watchLastDays(int days) =>
      _service.watchLastDays(days);
}
