import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/admin_activation/widgets/admin_activation_screen.dart';
import 'package:taxi_app/ui/admin_driver/widgets/admin_driver_screen.dart';

/// Pantallas a las que se va desde el panel del administrador.
abstract final class AdminNavigation {
  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  static Future<void> toDriver(BuildContext context, String driverId) =>
      _push(context, AdminDriverScreen(driverId: driverId));

  /// Aprobar o renovar su membresía.
  static Future<void> toActivation(BuildContext context, ManagedUser driver) =>
      _push(context, AdminActivationScreen(driver: driver));

  /// Pestañas: 0 Reportes, 1 Mensajes, 2 Sugerencias.
  static Future<void> toInbox(BuildContext context, int tab) => Navigator.of(
    context,
  ).pushNamed(RutasApp.adminHub, arguments: {'initialTab': tab});
}
