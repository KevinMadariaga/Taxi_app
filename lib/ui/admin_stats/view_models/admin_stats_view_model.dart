import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/stats/stats_repository.dart';
import 'package:taxi_app/domain/models/day_stats.dart';

/// Estadísticas del panel: el periodo (7 o 30 días) y el día elegido.
class AdminStatsViewModel extends ChangeNotifier {
  AdminStatsViewModel({required StatsRepository stats}) : _stats = stats {
    _listen();
  }

  static const ranges = [7, 30];

  final StatsRepository _stats;
  StreamSubscription<List<DayStats>>? _sub;

  int _range = 7;
  int get range => _range;

  /// `null` mientras carga.
  List<DayStats>? _days;
  List<DayStats>? get days => _days;

  bool _failed = false;
  bool get failed => _failed;

  /// Índice del día elegido; `null` = hoy (el último).
  int? _selected;
  int get selectedIndex {
    final days = _days ?? const [];
    return (_selected ?? days.length - 1).clamp(0, days.length - 1);
  }

  bool get isToday => selectedIndex == (_days?.length ?? 0) - 1;
  DayStats get selectedDay => _days![selectedIndex];
  bool get isEmpty => _days?.every((d) => d.created == 0) ?? false;

  void _listen() {
    _sub?.cancel();
    _failed = false;
    _sub = _stats
        .watchLastDays(_range)
        .listen(
          (days) {
            _days = days;
            notifyListeners();
          },
          onError: (Object e, StackTrace st) {
            _failed = true;
            notifyListeners();
            ErrorReporter.report(e, st, reason: 'admin_stats');
          },
        );
    notifyListeners();
  }

  void retry() => _listen();

  void setRange(int days) {
    _range = days;
    _selected = null;
    _days = null;
    _listen();
  }

  void select(int index) {
    _selected = index;
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
