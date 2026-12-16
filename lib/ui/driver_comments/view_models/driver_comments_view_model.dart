import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';

/// Comentarios que dejaron los pasajeros al calificar al conductor.
class DriverCommentsViewModel extends CompletedTripsViewModel {
  DriverCommentsViewModel({
    required super.auth,
    required super.trips,
    super.userId,
  }) : super(asDriver: true);

  /// Viajes con comentario, del más reciente al más viejo.
  List<Trip> get comments => [
    for (final trip in trips ?? const <Trip>[])
      if (trip.ratingByClient?.comment.isNotEmpty ?? false) trip,
  ]..sort((a, b) => (dateOf(b) ?? _never).compareTo(dateOf(a) ?? _never));

  static final _never = DateTime(0);

  static DateTime? dateOf(Trip trip) =>
      trip.ratingByClient?.date ?? trip.finishedAt;

  /// Solo el primer nombre: basta para reconocer el viaje sin mostrar el
  /// nombre completo del pasajero.
  static String passengerOf(Trip trip) {
    final first = trip.client.name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'Pasajero' : first;
  }
}
