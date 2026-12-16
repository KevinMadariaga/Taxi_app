enum InboxKind { reports, messages, suggestions }

/// Lo que los usuarios le mandan al administrador y no ha revisado.
abstract class AdminInboxRepository {
  /// Cuántos hay sin revisar, en vivo.
  Stream<int> watch(InboxKind kind);

  /// Avisa en el teléfono de lo nuevo mientras el panel está abierto.
  void startAlerts();
  void stopAlerts();
}
