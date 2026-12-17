import 'dart:async';

import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/trip_report.dart';

/// [AdminInboxRepository] en memoria.
class FakeAdminInboxRepository implements AdminInboxRepository {
  /// Lo que hay al abrir; con [fail] no se puede leer.
  final counts = <InboxKind, int>{};
  bool fail = false;
  bool isAlerting = false;

  final reports = StreamController<List<TripReport>>.broadcast();
  final suggestions = StreamController<List<AppSuggestion>>.broadcast();

  /// Marcados como vistos: `reporte r1`, `sugerencia s1`.
  final seen = <String>[];

  @override
  Stream<int> watch(InboxKind kind) => fail
      ? Stream.error(Exception('sin red'))
      : Stream.value(counts[kind] ?? 0);

  @override
  Stream<List<TripReport>> watchReports() =>
      fail ? Stream.error(Exception('sin red')) : reports.stream;

  @override
  Stream<List<AppSuggestion>> watchSuggestions() =>
      fail ? Stream.error(Exception('sin red')) : suggestions.stream;

  @override
  void markReportSeen(String id) => seen.add('reporte $id');

  @override
  void markSuggestionSeen(String id) => seen.add('sugerencia $id');

  @override
  void startAlerts() => isAlerting = true;

  @override
  void stopAlerts() => isAlerting = false;
}
