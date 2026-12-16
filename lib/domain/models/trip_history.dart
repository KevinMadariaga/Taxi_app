import 'trip.dart';

/// Viajes completados de un cliente o de un conductor, del más reciente al más
/// viejo.
class TripHistory {
  const TripHistory(this.trips, {required this.isComplete});

  final List<Trip> trips;

  /// `false`: salió de la copia del teléfono y pueden faltar viajes.
  final bool isComplete;
}
