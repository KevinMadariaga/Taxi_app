import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          DialogActions(
            action: action,
            onCancel: () => Navigator.of(dialog).pop(false),
            onAction: () => Navigator.of(dialog).pop(true),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> askToEnableGps(BuildContext context) => _ask(
  context,
  title: 'GPS desactivado',
  message:
      'El GPS está desactivado. Por favor actívelo para que la app pueda '
      'obtener su ubicación.',
  action: 'Activar',
);

Future<bool> askLocationPermission(BuildContext context) => _ask(
  context,
  title: 'Permiso de ubicación',
  message:
      'Necesitamos permiso de ubicación para mostrar su posición en el mapa. '
      'Por favor permita el permiso.',
  action: 'Permitir',
);

/// Explica por qué se necesita la ubicación "siempre" antes de pedirla.
Future<bool> explainBackgroundLocation(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _IconDialog(
        icon: Icons.location_on_rounded,
        title: 'Ubicación en segundo plano',
        message:
            'Para recibir solicitudes y compartir tu posición con los '
            'clientes mientras usas otras apps, necesitamos acceder a tu '
            'ubicación siempre, incluso en segundo plano.',
        note: Platform.isIOS
            ? 'En el diálogo que aparece a continuación, selecciona '
                  '"Siempre" para activar el seguimiento en segundo plano.'
            : null,
        action: 'Activar ubicación',
        dismiss: 'Recordar más tarde',
      ),
    ) ??
    false;

/// El sistema no dio "siempre": se cambia a mano. `true` = abrir Ajustes.
Future<bool> askToOpenLocationSettings(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _IconDialog(
        icon: Icons.location_off_rounded,
        title: 'Permiso insuficiente',
        message: Platform.isIOS
            ? 'Ve a Ajustes → Privacidad → Localización → Ride y selecciona '
                  '"Siempre".'
            : 'Ve a Ajustes → Aplicaciones → Ride → Permisos → Ubicación y '
                  'selecciona "Permitir todo el tiempo".',
        action: 'Abrir Ajustes',
        dismiss: 'Después',
      ),
    ) ??
    false;

/// RF-19: no le alcanza el saldo para esta solicitud. `true` = ir a recargar.
Future<bool> showRechargeNeeded(
  BuildContext context, {
  required int required,
}) => _iconChoice(
  context,
  icon: Icons.account_balance_wallet_rounded,
  title: 'Recarga saldo para aceptar nuevas solicitudes',
  message:
      'Para esta solicitud necesitas al menos '
      '${pesos(required)} de saldo. Las solicitudes te siguen '
      'llegando.',
  action: 'Recargar',
  dismiss: 'Ahora no',
);

/// RF-58: antes de aceptar o contraofertar su primera carrera. `true` =
/// seguir.
Future<bool> showFirstTripNotice(BuildContext context) => _iconChoice(
  context,
  icon: Icons.star_rounded,
  title: 'Tu primera carrera',
  message:
      'Por ser tu primera carrera no pagas comisión: cobra al cliente el '
      'valor completo.',
  note:
      'El cliente te paga directamente a ti. Después, para aceptar más '
      'solicitudes, recarga saldo.',
  action: 'Continuar',
  dismiss: 'Cancelar',
);

/// RF-59: terminó su primera carrera. `true` = ir a recargar.
Future<bool> showFirstTripDone(BuildContext context) => _iconChoice(
  context,
  icon: Icons.check_rounded,
  circleColor: AppColores.success,
  iconColor: Colors.white,
  title: '¡Completaste tu primera carrera!',
  message:
      'Para aceptar más solicitudes, recarga saldo. Necesitas al menos '
      '\$2.000 de saldo, o la comisión de la carrera si es mayor.',
  action: 'Recargar',
  dismiss: 'Después',
);

Future<bool> _iconChoice(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String action,
  required String dismiss,
  String? note,
  Color circleColor = AppColores.primary,
  Color iconColor = AppColores.ink900,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _IconDialog(
        icon: icon,
        circleColor: circleColor,
        iconColor: iconColor,
        title: title,
        message: message,
        note: note,
        action: action,
        dismiss: dismiss,
      ),
    ) ??
    false;

class _IconDialog extends StatelessWidget {
  const _IconDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
    this.circleColor = AppColores.primary,
    this.iconColor = AppColores.ink900,
    this.note,
    this.dismiss,
  });

  final IconData icon;
  final Color circleColor;
  final Color iconColor;
  final String title;
  final String message;
  final String? note;
  final String action;
  final String? dismiss;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      scrollable: true,
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: circleColor,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 38, color: iconColor),
          ),
          SizedBox(height: 16.h),
          Text(
            title,
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 10.h),
          Text(
            message,
            style: TextStyle(
              fontSize: 14.sp,
              color: palette.textSecondary,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          if (note case final note?) ...[
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.all(12.w),
              decoration: BoxDecoration(
                color: palette.grey100,
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                note,
                style: TextStyle(
                  fontSize: 12.sp,
                  color: palette.textSecondary,
                  height: 1.4,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
      actions: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              action,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.sp),
            ),
          ),
        ),
        if (dismiss case final dismiss?)
          Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(
                dismiss,
                style: TextStyle(color: palette.textSecondary, fontSize: 13.sp),
              ),
            ),
          ),
      ],
    );
  }
}
