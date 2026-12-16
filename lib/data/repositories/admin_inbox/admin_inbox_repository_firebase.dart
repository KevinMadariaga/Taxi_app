import 'dart:async';

import 'package:taxi_app/data/services/admin_inbox/admin_inbox_service.dart';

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
  void startAlerts() => unawaited(_service.startAlerts());

  @override
  void stopAlerts() => _service.stopAlerts();
}
