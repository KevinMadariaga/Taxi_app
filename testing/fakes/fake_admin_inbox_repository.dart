import 'dart:async';

import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';

/// [AdminInboxRepository] en memoria.
class FakeAdminInboxRepository implements AdminInboxRepository {
  /// Lo que hay al abrir; con [fail] no se puede leer.
  final counts = <InboxKind, int>{};
  bool fail = false;
  bool isAlerting = false;

  @override
  Stream<int> watch(InboxKind kind) => fail
      ? Stream.error(Exception('sin red'))
      : Stream.value(counts[kind] ?? 0);

  @override
  void startAlerts() => isAlerting = true;

  @override
  void stopAlerts() => isAlerting = false;
}
