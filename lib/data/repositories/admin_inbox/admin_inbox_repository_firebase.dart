import 'dart:async';

import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/admin_inbox/admin_inbox_service.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/trip_report.dart';

import 'admin_inbox_repository.dart';

class AdminInboxRepositoryFirebase implements AdminInboxRepository {
  AdminInboxRepositoryFirebase({required AdminInboxService service})
    : _service = service;

  final AdminInboxService _service;

  @override
  Stream<int> watch(InboxKind kind) => switch (kind) {
    InboxKind.reports => _service.watchReports(),
    InboxKind.messages => _service.watchMessages(),
    InboxKind.suggestions => _service.watchSuggestions(),
  };

  @override
  Stream<List<TripReport>> watchReports() => _service.watchReportList();

  @override
  Stream<List<AppSuggestion>> watchSuggestions() =>
      _service.watchSuggestionList();

  void _fireAndForget(String reason, Future<void> Function() write) =>
      unawaited(
        write().catchError(
          (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'admin_inbox: $reason'),
        ),
      );

  @override
  void markReportSeen(String id) =>
      _fireAndForget('reporte visto', () => _service.markReportSeen(id));

  @override
  void markSuggestionSeen(String id) =>
      _fireAndForget('sugerencia vista', () => _service.markSuggestionSeen(id));

  @override
  void startAlerts() => unawaited(_service.startAlerts());

  @override
  void stopAlerts() => _service.stopAlerts();
}
