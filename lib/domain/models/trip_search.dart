import 'package:taxi_app/core/modelos/vehicle_type.dart';

import 'coordinates.dart';

/// Contraoferta pendiente de un conductor sobre la solicitud en búsqueda.
class Counteroffer {
  const Counteroffer({
    required this.driverId,
    required this.driverName,
    required this.fare,
    this.driverPhoto,
    this.plate,
    this.createdAt,
    this.rating = 0,
    this.ratingCount = 0,
  });

  final String driverId;
  final String driverName;
  final String? driverPhoto;
  final String? plate;
  final double fare;
  final DateTime? createdAt;

  /// Promedio 0-5.
  final double rating;
  final int ratingCount;

  /// Identifica ESTA oferta: el mismo conductor con otro precio es otra.
  String get key => '$driverId:${fare.toStringAsFixed(0)}';
}

/// Estado de una solicitud mientras el cliente espera conductor.
class TripSearch {
  const TripSearch({
    required this.status,
    required this.fare,
    required this.vehicle,
    this.destination,
    this.notifiedDrivers,
    this.driverViews = 0,
    this.notifyWhenFound = false,
    this.offers = const [],
  });

  /// Ya normalizado con `SolicitudEstado.normalize`.
  final String status;
  final double fare;
  final VehicleType vehicle;
  final Coordinates? destination;

  /// Conductores a los que el servidor avisó; `null` mientras reparte.
  final int? notifiedDrivers;

  /// Conductores que abrieron la solicitud.
  final int driverViews;

  /// "Avísame cuando haya un conductor".
  final bool notifyWhenFound;

  /// Pendientes de respuesta del cliente, sin orden.
  final List<Counteroffer> offers;
}
