import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/presentacion/vistas/confirmar_solicitud_view.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/view/ayuda_view.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/view/notificaciones_view.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/view/seguridad_view.dart';
import 'package:taxi_app/screens/usuario_cliente/presentacion/view/soporte_view.dart';

/// Pantallas a las que se va desde el inicio del cliente (todavía legacy).
abstract final class ClientHomeNavigation {
  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  static Future<void> toSafety(BuildContext context) =>
      _push(context, const SeguridadView());

  static Future<void> toHelp(BuildContext context) =>
      _push(context, const AyudaView());

  static Future<void> toSupport(BuildContext context) =>
      _push(context, const SoporteView());

  static Future<void> toNotifications(BuildContext context) =>
      _push(context, const NotificacionesView());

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
  /// [origin] como recogida. [originAddress] se pide solo entonces (el
  /// inicio ya suele tenerla resuelta).
  static Future<void> toDestinationSearch(
    BuildContext context,
    Coordinates? origin, {
    required Future<String> Function() originAddress,
    VehicleType vehicle = VehicleType.carro,
  }) => Navigator.of(context).push(
    transicionSuave(
      LocationSearchScreen(
        title: '¿A dónde vamos?',
        searchHint: 'Tu destino',
        mapTitle: 'Elige tu destino en el mapa',
        currentLocation: origin,
        rememberPicks: true,
        destinationLayout: true,
        onPicked: (context, pick) async {
          final destination = pick.position;
          if (destination == null) return;
          if (origin == null) {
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
          final address = await originAddress();
          if (!context.mounted) return;
          await Navigator.of(context).push(
            transicionSuave(
              ConfirmarSolicitudView(
                origen: LocationModel(
                  position: LatLng(origin.latitude, origin.longitude),
                  title: address,
                  subtitle: address,
                ),
                destino: LocationModel(
                  position: LatLng(destination.latitude, destination.longitude),
                  title: pick.name,
                  subtitle: pick.address,
                ),
                vehiculoInicial: vehicle,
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
      ConfirmarSolicitudView(origen: origin, destino: destination),
    ),
  );
}
