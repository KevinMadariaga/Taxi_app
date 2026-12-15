import 'package:flutter/material.dart';
import 'package:taxi_app/caracteristicas/viaje_conductor/presentacion/vistas/viaje_conductor_screen.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/activacion_servicio_view.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/ayuda_conductor_view.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/notificaciones_conductor_view.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/seguridad_conductor_view.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/soporte_conductor_view.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

/// Pantallas a las que se va desde el inicio del conductor (todavía legacy).
abstract final class DriverHomeNavigation {
  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  static Future<void> toSafety(BuildContext context) =>
      _push(context, const SeguridadConductorView());

  static Future<void> toHelp(BuildContext context) =>
      _push(context, const AyudaConductorView());

  static Future<void> toSupport(BuildContext context) =>
      _push(context, const SoporteConductorView());

  static Future<void> toNotifications(BuildContext context) =>
      _push(context, const NotificacionesConductorView());

  static Future<void> toActivation(BuildContext context) =>
      _push(context, const ActivacionServicioView());

  /// Entra al viaje REEMPLAZANDO el inicio. Si quedara montado debajo, sus
  /// escuchas seguirían vivas y sus diálogos de GPS o membresía podrían salir
  /// encima del viaje, o sacar de él al conductor. Al terminar el viaje el
  /// inicio se reconstruye desde cero.
  static Future<void> toTrip(BuildContext context, String requestId) =>
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 220),
          reverseTransitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (_, _, _) => IntermediateTransitionView(
            delay: const Duration(seconds: 2),
            title: 'Servicio aceptado',
            subtitle: 'Abriendo ruta hacia el cliente...',
            nextBuilder: (_) => ViajeConductorScreen(viajeId: requestId),
            icon: Icons.local_taxi,
          ),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
}
