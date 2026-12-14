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
}
