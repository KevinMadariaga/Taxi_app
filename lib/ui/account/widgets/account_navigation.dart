import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/ui/safety/widgets/safety_screen.dart';
import 'package:taxi_app/ui/support/widgets/help_screen.dart';
import 'package:taxi_app/ui/vehicles/widgets/vehicles_screen.dart';

import '../view_models/account_view_model.dart';
import 'delete_account_screen.dart';
import 'membership_screen.dart';
import 'notifications_screen.dart';

/// Pantallas a las que se va desde Cuenta y Ajustes.
abstract final class AccountNavigation {
  static Future<T?> push<T>(BuildContext context, Widget page) =>
      Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

  static Future<void> toSafety(
    BuildContext context, {
    required bool isDriver,
  }) => push(context, SafetyScreen(isDriver: isDriver));

  /// Preguntas frecuentes y, al final, "Hablar con soporte".
  static Future<void> toHelp(BuildContext context, {required bool isDriver}) =>
      push(context, HelpScreen(isDriver: isDriver));

  static Future<void> toNotifications(
    BuildContext context, {
    required bool isDriver,
  }) => push(context, NotificationsScreen(isDriver: isDriver));

  static Future<void> toSupportChat(
    BuildContext context, {
    required bool isDriver,
  }) => Navigator.of(context).pushNamed(
    RutasApp.soporteChat,
    arguments: {'userType': isDriver ? 'conductor' : 'cliente'},
  );

  static Future<void> toMembership(BuildContext context, AccountViewModel vm) =>
      push(context, MembershipScreen(viewModel: vm));

  static Future<void> toVehicles(BuildContext context) =>
      push(context, const VehiclesScreen());

  static Future<void> toDriverRegistration(BuildContext context) =>
      push(context, const DriverRegistrationScreen());

  static Future<void> toDeleteAccount(BuildContext context) =>
      push(context, const DeleteAccountScreen());
}
