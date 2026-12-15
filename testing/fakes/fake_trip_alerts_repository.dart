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
