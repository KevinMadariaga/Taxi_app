import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';

/// [TripAlertsRepository] que anota los avisos en vez de mostrarlos.
class FakeTripAlertsRepository implements TripAlertsRepository {
  final alerts = <String>[];

  @override
  Future<void> counteroffers(String requestId, List<double> fares) async =>
      alerts.add('contraofertas:${fares.length}');

  @override
  Future<void> driverAssigned(String requestId) async => alerts.add('asignado');

  @override
  Future<void> suggestNewOffer() async => alerts.add('proponer');

  @override
  Future<void> cancelledForInactivity(String requestId) async =>
      alerts.add('inactividad');

  @override
  void searchCancelled(String requestId) => alerts.add('cancelada');

  /// Pantallas abiertas ahora mismo.
  final openScreens = <String>[];

  @override
  void screenOpened(String requestId) => openScreens.add(requestId);

  @override
  void screenClosed(String requestId) => openScreens.remove(requestId);

  @override
  Future<void> chatMessage({
    required String tripId,
    required String userId,
    required String from,
    required String text,
    int count = 1,
  }) async => alerts.add('chat:$count:$text');

  /// Chats abiertos ahora mismo.
  final openChats = <String>[];

  @override
  void chatOpened(String tripId) => openChats.add(tripId);

  @override
  void chatClosed(String tripId) => openChats.remove(tripId);

  @override
  Future<void> tripProgress({
    required bool toDestination,
    required String eta,
    required String distance,
    required double progress,
  }) async => alerts.add('progreso:${toDestination ? 'destino' : 'recogida'}');

  @override
  Future<void> driverNearby(String tripId) async => alerts.add('cerca');

  @override
  Future<void> tripOngoing() async => alerts.add('en curso');

  @override
  Future<void> tripFinished(String tripId, {required bool asDriver}) async =>
      alerts.add('terminado');

  @override
  Future<void> clearAll() async => alerts.add('limpiar');

  @override
  Future<void> paymentMethodChanged(String tripId, String method) async =>
      alerts.add('pago:$method');

  @override
  Future<void> clientOnTheWay(String tripId) async => alerts.add('en camino');

  @override
  Future<void> clientNoResponse(String tripId) async =>
      alerts.add('sin respuesta');

  @override
  Future<void> cancelledByClient(String tripId) async =>
      alerts.add('cancelado por cliente');

  @override
  Future<void> membershipActivated(String driverId) async =>
      alerts.add('membresia');

  /// Clientes cuyo aviso de solicitud se retiró.
  final dismissed = <String>{};

  /// Con qué clientes vigentes se revisaron los avisos viejos.
  final staleChecks = <Set<String>>[];

  @override
  Future<void> dismissIncomingRequests(Set<String> clientIds) async =>
      dismissed.addAll(clientIds);

  @override
  Future<void> dismissStaleIncomingRequests(
    Set<String> currentClientIds,
  ) async => staleChecks.add(currentClientIds);
}
