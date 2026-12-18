import 'package:taxi_app/core/constants/solicitud_estado.dart';

import 'coordinates.dart';
import 'payment_accounts.dart';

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
    this.payments = const PaymentAccounts(),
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

  /// Del conductor: a dónde se le paga por Nequi o transferencia.
  final PaymentAccounts payments;
}

/// Calificación del viaje, de 1 a 5 estrellas.
class TripRating {
  const TripRating(this.stars, [this.comment = '', this.date]);

  /// 0 en viajes viejos que solo guardaron el comentario.
  final double stars;
  final String comment;

  /// `null` en las más viejas, que no la guardaban.
  final DateTime? date;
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
    this.fareAdjustment = 0,
    this.paymentMethod = '',
    this.isMoto = false,
    this.waitingSince,
    this.clientExtendedWait = false,
    this.notifyWhenFound = false,
    this.serverTime,
    this.finishedAt,
    this.cancelledOnRoute = false,
    this.ratingByClient,
    this.ratingByDriver,
  });

  final String id;

  /// Ya pasado por `SolicitudEstado.normalize`. Vacío: el documento no existe.
  final String status;
  final TripParty client;
  final TripParty driver;
  final String destinationAddress;
  final Coordinates? destination;
  final double fare;

  /// Lo que [fare] ya trae de más, o de menos si debe el conductor, por la
  /// penalización de un viaje anterior.
  final double fareAdjustment;
  final String paymentMethod;
  final bool isMoto;

  /// Cuándo empezó la espera del cliente, con la hora del servidor: los dos
  /// teléfonos cuentan desde el mismo instante. `null` si no ha empezado.
  final DateTime? waitingSince;

  /// El cliente ya usó su única ampliación de la espera.
  final bool clientExtendedWait;

  /// El cliente dejó la búsqueda en segundo plano con "Avísame".
  final bool notifyWhenFound;

  /// Cuándo se escribió este cambio, con la hora del servidor; `null` si salió
  /// de la copia del teléfono.
  final DateTime? serverTime;

  final DateTime? finishedAt;

  /// Se canceló con el pasajero a bordo, camino al destino. Lo marca el
  /// servidor.
  final bool cancelledOnRoute;

  /// Sale en el historial: completado, o cancelado en ruta.
  bool get isInHistory =>
      status == SolicitudEstado.completado ||
      (status == SolicitudEstado.cancelado && cancelledOnRoute);

  /// La que el cliente le dio al conductor; `null` si no ha calificado.
  final TripRating? ratingByClient;

  /// La que el conductor le dio al cliente.
  final TripRating? ratingByDriver;
}

/// La solicitud ya no se puede leer: la borraron o pasó a otro conductor.
class TripUnavailableException implements Exception {
  const TripUnavailableException();
}
