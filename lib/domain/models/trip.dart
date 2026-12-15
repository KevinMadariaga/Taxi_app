import 'coordinates.dart';

/// El cliente o el conductor, con los datos copiados en la solicitud (no su
/// perfil: las reglas no dejan leer el de otro usuario).
class TripParty {
  const TripParty({
    this.id = '',
    this.name = '',
    this.photoUrl = '',
    this.vehiclePhotoUrl = '',
    this.plate = '',
    this.vehicleModel = '',
    this.vehicleColor = '',
    this.rating = 0,
    this.ratingCount = 0,
    this.address = '',
    this.position,
  });

  final String id;
  final String name;
  final String photoUrl;
  final String vehiclePhotoUrl;
  final String plate;
  final String vehicleModel;
  final String vehicleColor;
  final double rating;
  final int ratingCount;
  final String address;

  /// Del conductor, en vivo; del cliente, el punto de recogida.
  final Coordinates? position;
}

/// Viaje en curso (`solicitudes/{id}`), de `asignado` a `completado`.
class Trip {
  const Trip({
    required this.id,
    required this.status,
    this.client = const TripParty(),
    this.driver = const TripParty(),
    this.destinationAddress = '',
    this.destination,
    this.fare = 0,
    this.paymentMethod = '',
    this.isMoto = false,
    this.waitingSince,
  });

  final String id;

  /// Ya pasado por `SolicitudEstado.normalize`. Vacío: el documento no existe.
  final String status;
  final TripParty client;
  final TripParty driver;
  final String destinationAddress;
  final Coordinates? destination;
  final double fare;
  final String paymentMethod;
  final bool isMoto;

  /// Cuándo empezó la espera del cliente, con la hora del servidor: los dos
  /// teléfonos cuentan desde el mismo instante. `null` si no ha empezado.
  final DateTime? waitingSince;
}

/// La solicitud ya no se puede leer: la borraron o pasó a otro conductor.
class TripUnavailableException implements Exception {
  const TripUnavailableException();
}
