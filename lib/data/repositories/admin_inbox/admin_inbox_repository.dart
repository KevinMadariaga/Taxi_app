import 'package:taxi_app/domain/models/app_suggestion.dart';
import 'package:taxi_app/domain/models/trip_report.dart';

enum InboxKind { reports, messages, suggestions }

/// Lo que los usuarios le mandan al administrador. Los mensajes viven en
/// `SupportChatRepository`.
abstract class AdminInboxRepository {
  /// Cuántos hay sin revisar, en vivo.
  Stream<int> watch(InboxKind kind);

  /// Del más nuevo al más viejo, en vivo.
  Stream<List<TripReport>> watchReports();
  Stream<List<AppSuggestion>> watchSuggestions();

  /// Sin esperar: sin red no termina, y no debe frenar abrir el detalle.
  void markReportSeen(String id);
  void markSuggestionSeen(String id);

  /// Avisa en el teléfono de lo nuevo mientras el panel está abierto.
  void startAlerts();
  void stopAlerts();
}
