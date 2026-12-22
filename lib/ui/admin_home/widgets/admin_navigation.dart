import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/ui/admin_driver/widgets/admin_driver_screen.dart';
import 'package:taxi_app/ui/admin_identity/widgets/admin_identity_review_screen.dart';

/// Pantallas a las que se va desde el panel del administrador.
abstract final class AdminNavigation {
  static Future<void> _push(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  static Future<void> toDriver(BuildContext context, String driverId) =>
      _push(context, AdminDriverScreen(driverId: driverId));

  /// Conductores por validar su identidad.
  static Future<void> toIdentityReviews(BuildContext context) =>
      Navigator.of(context).pushNamed(RutasApp.adminIdentidad);

  /// Revisar la identidad de un conductor o desbloquearlo.
  static Future<void> toIdentityReview(BuildContext context, String driverId) =>
      _push(context, AdminIdentityReviewScreen(driverId: driverId));

  /// Pestañas: 0 Reportes, 1 Mensajes, 2 Sugerencias.
  static Future<void> toInbox(BuildContext context, int tab) => Navigator.of(
    context,
  ).pushNamed(RutasApp.adminHub, arguments: {'initialTab': tab});
}
