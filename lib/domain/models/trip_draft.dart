import 'package:taxi_app/core/modelos/vehicle_type.dart';

import 'trip_stop.dart';

/// Lo que el cliente confirmó antes de pedir el viaje.
class TripDraft {
  const TripDraft({
    required this.origin,
    required this.destination,
    required this.vehicle,
    required this.paymentMethod,
    required this.comment,
    required this.fare,
    this.scheduledFor,
  });

  final TripStop origin;
  final TripStop destination;
  final VehicleType vehicle;
  final String paymentMethod;
  final String comment;

  /// Precio ofrecido, solo dígitos.
  final String fare;

  /// Viaje programado; `null` = buscar conductor ahora.
  final DateTime? scheduledFor;
}
