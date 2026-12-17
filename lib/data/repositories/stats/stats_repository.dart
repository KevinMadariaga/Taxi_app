import 'package:taxi_app/domain/models/day_stats.dart';

/// Estadísticas diarias de las solicitudes, para el panel.
abstract class StatsRepository {
  /// Los últimos [days] días hasta hoy (el más viejo primero), en vivo.
  Stream<List<DayStats>> watchLastDays(int days);
}
