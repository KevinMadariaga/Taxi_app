import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:taxi_app/utils/colombia_time.dart';

/// Lo que pasó con las solicitudes creadas un día (hora de Colombia).
/// Lo cuentan las Cloud Functions `estadisticas*` en el momento de cada
/// evento: las canceladas se borran a los 30 min y no se podrían contar
/// después.
@immutable
class DayStats {
  const DayStats({
    required this.day,
    this.created = 0,
    this.completed = 0,
    this.cancelled = 0,
    this.unanswered = 0,
    this.uniqueClients = 0,
    this.byHour = const [],
  });

  /// Medianoche del día (fecha local, sin hora).
  final DateTime day;
  final int created;
  final int completed;
  final int cancelled;
  final int unanswered;

  /// Usuarios distintos que crearon al menos una solicitud ese día.
  final int uniqueClients;

  /// Solicitudes creadas por hora (24 posiciones; vacío si no hubo).
  final List<int> byHour;

  /// Creadas que todavía no llegan a un final (buscando, en viaje…).
  int get inProgress =>
      math.max(0, created - completed - cancelled - unanswered);

  /// Fracción de las creadas que se completó (0 si no hubo).
  double get completionRate => created == 0 ? 0 : completed / created;

  int atHour(int h) => h < byHour.length ? byHour[h] : 0;
}

/// Hoy en Colombia, a medianoche.
DateTime todayInColombia([DateTime? now]) =>
    dateOnly(colombiaTime(now ?? DateTime.now()));

/// Clave del documento: `AAAA-MM-DD`.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// Los últimos [n] días hasta [today] (el más viejo primero), con ceros en
/// los días sin documento: la gráfica no debe saltarse días sin viajes.
List<DayStats> fillDays(
  List<DayStats> data, {
  required DateTime today,
  required int n,
}) {
  final byKey = {for (final d in data) dayKey(d.day): d};
  return [
    for (var i = n - 1; i >= 0; i--)
      byKey[dayKey(DateTime(today.year, today.month, today.day - i))] ??
          DayStats(day: DateTime(today.year, today.month, today.day - i)),
  ];
}
