import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/support_chat_summary.dart';
import 'package:taxi_app/domain/models/trip_report.dart';

/// Bandeja del administrador: reportes, mensajes de soporte y sugerencias.
class AdminInboxViewModel extends ChangeNotifier {
  AdminInboxViewModel({
    required AdminInboxRepository inbox,
    required SupportChatRepository chats,
    DateTime Function()? now,
  }) : _inbox = inbox,
       _chats = chats,
       _now = now ?? DateTime.now {
    for (final kind in InboxKind.values) {
      listen(kind);
      // La misma consulta que el inicio: Firestore comparte la escucha.
      _countSubs.add(
        _inbox.watch(kind).listen((n) {
          _unread[kind] = n;
          notifyListeners();
        }, onError: (_) {}),
      );
    }
  }

  final AdminInboxRepository _inbox;
  final SupportChatRepository _chats;
  final DateTime Function() _now;
  DateTime get now => _now();

  final _subs = <InboxKind, StreamSubscription<void>>{};
  final _countSubs = <StreamSubscription<int>>[];
  final _unread = <InboxKind, int>{};
  final _failed = <InboxKind>{};

  List<TripReport>? _reports;
  List<SupportChatSummary>? _conversations;
  List<AppSuggestion>? _suggestions;

  /// `null` mientras carga.
  List<TripReport>? get reports => _reports;
  List<SupportChatSummary>? get conversations => _conversations;
  List<AppSuggestion>? get suggestions => _suggestions;

  bool failed(InboxKind kind) => _failed.contains(kind);

  /// Sin revisar, para el número de cada pestaña.
  int unread(InboxKind kind) => _unread[kind] ?? 0;

  /// Empieza a escuchar [kind], o reintenta si falló.
  void listen(InboxKind kind) {
    _subs.remove(kind)?.cancel();
    _failed.remove(kind);
    void onError(Object e, StackTrace st) {
      _failed.add(kind);
      notifyListeners();
      ErrorReporter.report(e, st, reason: 'bandeja del admin: ${kind.name}');
    }

    StreamSubscription<void> watch<T>(
      Stream<List<T>> stream,
      void Function(List<T>) set,
    ) => stream.listen((value) {
      set(value);
      notifyListeners();
    }, onError: onError);

    _subs[kind] = switch (kind) {
      InboxKind.reports => watch(_inbox.watchReports(), (v) => _reports = v),
      InboxKind.messages => watch(
        _chats.watchConversations(),
        (v) => _conversations = v,
      ),
      InboxKind.suggestions => watch(
        _inbox.watchSuggestions(),
        (v) => _suggestions = v,
      ),
    };
    notifyListeners();
  }

  void openReport(TripReport report) {
    if (!report.seen) _inbox.markReportSeen(report.id);
  }

  void openSuggestion(AppSuggestion suggestion) {
    if (!suggestion.seen) _inbox.markSuggestionSeen(suggestion.id);
  }

  @override
  void dispose() {
    for (final sub in [..._subs.values, ..._countSubs]) {
      sub.cancel();
    }
    super.dispose();
  }
}
