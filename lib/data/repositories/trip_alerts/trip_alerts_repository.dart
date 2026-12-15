/// Avisos locales del viaje (sirven con la app en segundo plano).
/// Nunca fallan: un aviso que no sale no debe cortar el flujo.
abstract class TripAlertsRepository {
  /// Una sola notificación por tanda de contraofertas nuevas.
  Future<void> counteroffers(String requestId, List<double> fares);

  Future<void> driverAssigned(String requestId);

  /// "¿Quieres cambiar tu oferta?" tras un rato sin conductor.
  Future<void> suggestNewOffer();

  Future<void> cancelledForInactivity(String requestId);

  /// El propio cliente canceló la búsqueda: el aviso del servidor sale una
  /// vez y se borra solo, sin acumularse.
  void searchCancelled(String requestId);

  /// La pantalla de [requestId] ya avisa por su cuenta: mientras esté abierta,
  /// el push en primer plano del mismo viaje no sale (si no, salen dos).
  void screenOpened(String requestId);

  void screenClosed(String requestId);

  /// Al conductor: un admin le activó la membresía con la app abierta.
  Future<void> membershipActivated(String driverId);

  /// Borra de la bandeja del conductor el "Solicitud entrante" de estos
  /// clientes, que ya no tienen ninguna disponible.
  Future<void> dismissIncomingRequests(Set<String> clientIds);

  /// Igual, con los avisos que quedaron de antes de abrir la app: si se
  /// cerró a la fuerza, el push que los retira no llegó.
  Future<void> dismissStaleIncomingRequests(Set<String> currentClientIds);
}
