import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_status_banner.dart';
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
            'Ride recopila tu ubicación para mostrársela a los clientes y '
            'seguir tu viaje. Esto también ocurre cuando la app está cerrada '
            'o no la estás usando, mientras estás conectado para recibir '
            'solicitudes y durante el viaje.',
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

/// 002 RF-48: tocó Aceptar u Ofertar sin la identidad validada, o el servidor
/// lo rechazó por eso. [state] `null`: el servidor no dijo el estado (diálogo
/// genérico). [commissionMode]: desde la entrada en vigor ya no le llegan
/// solicitudes. `true` = el botón principal (validar, corregir, ver o soporte).
Future<bool> showIdentityRequired(
  BuildContext context, {
  required IdentityState? state,
  required bool commissionMode,
}) async {
  final texts = identityRequiredTexts(state, commissionMode: commissionMode);
  return await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(texts.title, textAlign: TextAlign.center),
          content: Text(texts.message, textAlign: TextAlign.center),
          actions: [
            DialogActions(
              cancel: texts.cancel,
              action: texts.action,
              onCancel: () => Navigator.of(dialog).pop(false),
              onAction: () => Navigator.of(dialog).pop(true),
            ),
          ],
        ),
      ) ??
      false;
}

/// Textos de RF-48 por estado y fase.
({String title, String message, String cancel, String action})
identityRequiredTexts(IdentityState? state, {required bool commissionMode}) {
  const validate = 'Valida tu identidad para aceptar solicitudes';
  const fix = 'Corrige tu validación para aceptar solicitudes';
  return switch (state) {
    IdentityState.unverified => (
      title: validate,
      message:
          'Un administrador debe comprobar que eres la persona de tu foto de '
          'perfil. ${commissionMode ? 'Hasta que la apruebe no te llegarán solicitudes nuevas.' : 'Las solicitudes te siguen llegando.'}',
      cancel: 'Ahora no',
      action: 'Validar identidad',
    ),
    IdentityState.rejected => (
      title: fix,
      message:
          'Un administrador revisó tus fotos y hay algo por corregir. Mira el '
          'motivo y envíalas de nuevo. ${commissionMode ? 'Hasta que las apruebe no te llegarán solicitudes nuevas.' : 'Las solicitudes te siguen llegando.'}',
      cancel: 'Ahora no',
      action: 'Corregir',
    ),
    IdentityState.inReview => (
      title: 'Tus fotos están en revisión',
      message:
          'Podrás aceptar solicitudes cuando un administrador las apruebe. '
          '${commissionMode ? 'Te avisaremos cuando termine. Mientras tanto no te llegarán solicitudes nuevas.' : 'Te avisaremos cuando termine; mientras tanto te siguen llegando.'}',
      cancel: 'Entendido',
      action: 'Ver estado',
    ),
    IdentityState.blocked => (
      title: 'Tu validación está bloqueada',
      message:
          'Usaste los 3 intentos. Escríbenos por el chat de soporte para '
          'continuar. ${commissionMode ? 'Mientras tanto no te llegarán solicitudes nuevas.' : 'Las solicitudes te siguen llegando, pero no puedes aceptarlas.'}',
      cancel: 'Ahora no',
      action: 'Escribir a soporte',
    ),
    // Sin estado (o uno que no lo explica): el genérico, igual en las dos
    // fases.
    IdentityState.verified || null => (
      title: validate,
      message: 'Revisa el estado de tu validación para continuar.',
      cancel: 'Ahora no',
      action: 'Validar identidad',
    ),
  };
}

/// Validado pero sin el registro aprobado (004, respuesta 34): mismos textos
/// que el aviso del inicio. `true` = ir a enviarlo o corregirlo (en revisión
/// no hay a dónde ir: solo "Entendido").
Future<bool> showRegistrationRequired(
  BuildContext context,
  RegistrationState state, {
  String? reason,
}) async {
  final notice = registrationNotice(state, reason: reason);
  if (notice == null) return false;
  final action = notice.action;
  return await showDialog<bool>(
            context: context,
            builder: (_) => _IconDialog(
              icon: notice.icon,
              title: notice.title,
              message: notice.message,
              action: action ?? 'Entendido',
              dismiss: action == null ? null : 'Ahora no',
            ),
          ) ==
          true &&
      action != null;
}

/// 004 RF-19: tocó Aceptar u Ofertar con la tarjeta exigida y sin ella, o el
/// servidor lo rechazó por eso. Mismos textos que el aviso del inicio con la
/// exigencia encendida, siempre con "aceptar". `true` = ir a la captura (en
/// revisión no hay a dónde ir: solo "Entendido").
Future<bool> showCardRequired(BuildContext context, VehicleCard card) async {
  final notice = cardNotice(
    state: card.state,
    vehicleType: card.type,
    requiresCard: true,
    commissionMode: false,
    reason: card.rejection?.reason,
  );
  final action = notice.action;
  return await showDialog<bool>(
            context: context,
            builder: (_) => _IconDialog(
              icon: notice.icon,
              title: notice.title,
              message: notice.message,
              action: action ?? 'Entendido',
              dismiss: action == null ? null : 'Ahora no',
            ),
          ) ==
          true &&
      action != null;
}

/// RF-19: no le alcanza el saldo para esta solicitud. `true` = ir a recargar.
Future<bool> showRechargeNeeded(
  BuildContext context, {
  required int required,
}) => _iconChoice(
  context,
  icon: Icons.account_balance_wallet_rounded,
  title: DriverStatus.topUpMessage,
  message:
      'Para esta solicitud necesitas al menos '
      '${pesos(required)} de saldo para comisiones. Las solicitudes te siguen '
      'llegando.',
  action: 'Abonar',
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
      'solicitudes, abona a tus comisiones.',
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
      'Para aceptar más solicitudes, abona a tus comisiones. Necesitas al '
      'menos ${pesos(DriverStatus.minBalance)} de saldo, o la comisión de la carrera si es mayor.',
  action: 'Abonar',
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
