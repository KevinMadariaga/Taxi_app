import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/confirmar_solicitud/presentacion/vistas/confirmar_solicitud_view.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/presentacion/vistas/seleccion_destino_screen.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/pickup_location/view_models/pickup_location_view_model.dart';
import 'package:taxi_app/ui/pickup_location/widgets/pickup_location_screen.dart';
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

  static Future<PickupSelection?> toPickupLocation(
    BuildContext context,
    Coordinates? currentLocation,
  ) => Navigator.of(context).push<PickupSelection>(
    transicionSuave(PickupLocationScreen(currentLocation: currentLocation)),
  );

  static Future<void> toDestinationSearch(
    BuildContext context,
    Coordinates? currentLocation, {
    String? originAddress,
    VehicleType vehicle = VehicleType.carro,
  }) => Navigator.of(context).push(
    transicionSuave(
      SeleccionDestinoScreen(
        currentLocation: currentLocation == null
            ? null
            : LatLng(currentLocation.latitude, currentLocation.longitude),
        origenDireccionInicial: originAddress,
        vehiculoInicial: vehicle,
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
