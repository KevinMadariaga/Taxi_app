import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/domain/models/coordinates.dart';

extension CoordinatesToLatLng on Coordinates {
  LatLng get latLng => LatLng(latitude, longitude);
}

extension LatLngToCoordinates on LatLng {
  Coordinates get coordinates => Coordinates(latitude, longitude);
}

/// Tiempo de manejo para [meters] de calle, a 26 km/h (velocidad de ciudad).
Duration etaForDistance(double meters) =>
    Duration(seconds: (meters / (26 * 1000 / 3600)).round());

/// "6 min"; nunca menos de un minuto.
String formatEta(Duration eta) =>
    '${eta.inMinutes < 1 ? 1 : eta.inMinutes} min';
