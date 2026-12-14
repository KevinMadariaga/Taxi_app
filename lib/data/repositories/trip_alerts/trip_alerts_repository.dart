/// Avisos locales del viaje del cliente (sirven con la app en segundo plano).
/// Nunca fallan: un aviso que no sale no debe cortar el flujo.
abstract class TripAlertsRepository {
  /// Una sola notificación por tanda de contraofertas nuevas.
  Future<void> counteroffers(String requestId, List<double> fares);

  Future<void> driverAssigned(String requestId);

  /// "¿Quieres cambiar tu oferta?" tras un rato sin conductor.
  Future<void> suggestNewOffer();

  Future<void> cancelledForInactivity(String requestId);
}
