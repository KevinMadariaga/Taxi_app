import 'package:flutter/material.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/ui/account/widgets/edit_profile_screen.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/ui/driver_trip/widgets/driver_trip_screen.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

/// Pantallas a las que se va desde el inicio del conductor.
abstract final class DriverHomeNavigation {
  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  /// Editar perfil, para registrar los medios de pago.
  static Future<void> toEditProfile(
    BuildContext context,
    String userId,
    AccountProfile profile,
  ) => _push(
    context,
    EditProfileScreen(userId: userId, profile: profile, isDriver: true),
  );

  /// "Ser conductor", desde el aviso del registro (004 RF-25).
  static Future<void> toDriverRegistration(BuildContext context) =>
      _push(context, const DriverRegistrationScreen());

  /// "Mis vehículos", para completar el que está en uso.
  static Future<void> toVehicles(BuildContext context) =>
      _push(context, const VehiclesScreen());

  /// Entra al viaje REEMPLAZANDO el inicio. Si quedara montado debajo, sus
  /// escuchas seguirían vivas y sus diálogos de GPS o de saldo podrían salir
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
            nextBuilder: (_) => DriverTripScreen(tripId: requestId),
            icon: Icons.local_taxi,
          ),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      );
}
