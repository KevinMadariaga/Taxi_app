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

  /// Mensajes nuevos en el chat de [tripId], que le llegan a [userId]. [from]
  /// es quien escribe: "conductor" o "cliente".
  Future<void> chatMessage({
    required String tripId,
    required String userId,
    required String from,
    required String text,
    int count = 1,
  });

  /// Con el chat abierto no salen los push de sus mensajes.
  void chatOpened(String tripId);

  void chatClosed(String tripId);

  /// Tiempo y distancia del viaje en la bandeja: cada llamada reemplaza a la
  /// anterior, sin sonar. [progress] va de 0 a 1.
  Future<void> tripProgress({
    required bool toDestination,
    required String eta,
    required String distance,
    required double progress,
  });

  /// "Tu conductor está cerca".
  Future<void> driverNearby(String tripId);

  /// Al abrir la app volvió a su viaje en curso.
  Future<void> tripOngoing();

  /// El viaje se completó: se muestra al abrir su resumen.
  Future<void> tripFinished(String tripId, {required bool asDriver});

  /// Vacía la bandeja: el viaje terminó y sus avisos ya no sirven.
  Future<void> clearAll();

  /// Al conductor, durante el viaje.
  Future<void> paymentMethodChanged(String tripId, String method);
  Future<void> clientOnTheWay(String tripId);
  Future<void> clientNoResponse(String tripId);
  Future<void> cancelledByClient(String tripId);

  /// Al conductor: un admin le activó la membresía con la app abierta.
  Future<void> membershipActivated(String driverId);

  /// Borra de la bandeja del conductor el "Solicitud entrante" de estos
  /// clientes, que ya no tienen ninguna disponible.
  Future<void> dismissIncomingRequests(Set<String> clientIds);

  /// Igual, con los avisos que quedaron de antes de abrir la app: si se
  /// cerró a la fuerza, el push que los retira no llegó.
  Future<void> dismissStaleIncomingRequests(Set<String> currentClientIds);
}
