import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/ui/confirm_trip/widgets/confirm_trip_screen.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart';

/// Pantallas a las que se va desde el inicio del cliente (todavía legacy).
abstract final class ClientHomeNavigation {
  static Future<PlacePick?> toPickupLocation(
    BuildContext context,
    Coordinates? currentLocation,
  ) => Navigator.of(context).push<PlacePick>(
    transicionSuave(
      LocationSearchScreen(
        title: '¿Dónde te recogemos?',
        mapTitle: 'Elige el punto de recogida',
        currentLocation: currentLocation,
        showCurrentLocation: true,
      ),
    ),
  );

  /// "¿A dónde vamos?": al elegir el destino sigue a confirmar el viaje con
  /// la recogida de ese momento ([origin]), no la de cuando se abrió: el GPS
  /// pudo llegar o moverse mientras escribía. [originAddress] es la de ese
  /// mismo punto.
  static Future<void> toDestinationSearch(
    BuildContext context,
    Coordinates? Function() origin, {
    required Future<String> Function(Coordinates) originAddress,
    VehicleType? vehicle,
  }) => Navigator.of(context).push(
    transicionSuave(
      LocationSearchScreen(
        title: '¿A dónde vamos?',
        searchHint: 'Tu destino',
        mapTitle: 'Elige tu destino en el mapa',
        currentLocation: origin(),
        rememberPicks: true,
        destinationLayout: true,
        onPicked: (context, pick) async {
          final destination = pick.position;
          if (destination == null) return;
          final from = origin();
          if (from == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Activa la ubicación o elige dónde te recogemos.',
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
            return;
          }
          final address = await originAddress(from);
          if (!context.mounted) return;
          await Navigator.of(context).push(
            transicionSuave(
              ConfirmTripScreen(
                origin: LocationModel(
                  position: LatLng(from.latitude, from.longitude),
                  title: address,
                  subtitle: address,
                ),
                destination: LocationModel(
                  position: LatLng(destination.latitude, destination.longitude),
                  title: pick.name,
                  subtitle: pick.address,
                ),
                vehicle: vehicle,
              ),
            ),
          );
        },
      ),
    ),
  );

  static Future<void> toConfirmTrip(
    BuildContext context, {
    required LocationModel origin,
    required LocationModel destination,
  }) => Navigator.of(context).push(
    transicionSuave(
      ConfirmTripScreen(origin: origin, destination: destination),
    ),
  );
}
