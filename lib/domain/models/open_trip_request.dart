import 'connected_driver.dart';
import 'coordinates.dart';

/// Solicitud en búsqueda, tal como la ve un conductor.
class OpenTripRequest {
  const OpenTripRequest({
    required this.id,
    required this.clientId,
    required this.pickup,
    this.clientName,
    this.clientPhotoUrl,
    this.pickupAddress,
    this.destination,
    this.destinationAddress,
    this.paymentMethod,
    this.comment,
    this.fare,
    this.myOffer,
    this.vehicleType,
    this.distanceKm,
  });

  final String id;
  final String clientId;
  final Coordinates pickup;
  final String? clientName;
  final String? clientPhotoUrl;
  final String? pickupAddress;
  final Coordinates? destination;
  final String? destinationAddress;
  final String? paymentMethod;
  final String? comment;

  /// Lo que ofrece el cliente.
  final double? fare;

  /// Contraoferta vigente del conductor que mira; nunca la de otro.
  final double? myOffer;
  final String? vehicleType;

  /// Del conductor a la recogida; `null` mientras no hay GPS.
  final double? distanceKm;

  OpenTripRequest copyWith({
    String? pickupAddress,
    double? myOffer,
    double? distanceKm,
  }) => OpenTripRequest(
    id: id,
    clientId: clientId,
    pickup: pickup,
    clientName: clientName,
    clientPhotoUrl: clientPhotoUrl,
    pickupAddress: pickupAddress ?? this.pickupAddress,
    destination: destination,
    destinationAddress: destinationAddress,
    paymentMethod: paymentMethod,
    comment: comment,
    fare: fare,
    myOffer: myOffer ?? this.myOffer,
    vehicleType: vehicleType,
    distanceKm: distanceKm ?? this.distanceKm,
  );

  OpenTripRequest measuredFrom(Coordinates? driver) => driver == null
      ? this
      : copyWith(distanceKm: driver.distanceTo(pickup) / 1000);
}

/// Mismo radio que usa `onNuevaSolicitudCreada` para avisar al conductor.
const double nearbyRequestsRadiusKm = ConnectedDriver.visibleMeters / 1000;

/// Solicitudes que le sirven al conductor, de la más cercana a la más
/// lejana. Sin GPS todavía se muestran todas; sin tipo de vehículo (perfiles
/// viejos) no se filtra por vehículo.
List<OpenTripRequest> nearbyRequests(
  Iterable<OpenTripRequest> requests, {
  required Coordinates? driver,
  required String? vehicleType,
}) {
  double distance(OpenTripRequest r) => r.distanceKm ?? double.maxFinite;
  return [
    for (final r in requests.map((r) => r.measuredFrom(driver)))
      if ((r.distanceKm ?? 0) <= nearbyRequestsRadiusKm &&
          (vehicleType == null ||
              r.vehicleType == null ||
              r.vehicleType == vehicleType))
        r,
  ]..sort((a, b) => distance(a).compareTo(distance(b)));
}

/// Qué pasó con la solicitud que el conductor tiene abierta.
enum RequestAvailability {
  open,

  /// El viaje quedó asignado a este conductor.
  assignedToMe,
  cancelledByClient,

  /// Ya no está disponible sin que se pueda saber por qué: al salir de
  /// `buscando` las reglas cortan la lectura, tanto si la tomó otro
  /// conductor como si el cliente la canceló.
  unavailable,
}
