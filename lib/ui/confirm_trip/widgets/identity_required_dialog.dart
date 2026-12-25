import 'package:flutter/material.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';

/// Lo que eligió en el diálogo; `null` = se quedó en el detalle.
enum IdentityDialogChoice { validate, support }

/// Al pedir sin la identidad validada con la exigencia encendida (004 RF-7).
/// No crea nada: quien llama conserva lo elegido. Validada no muestra nada.
Future<IdentityDialogChoice?> showIdentityRequiredDialog(
  BuildContext context,
  IdentityState state,
) async {
  final (title, message, cancel, action, choice) = switch (state) {
    IdentityState.verified => (null, '', '', '', null),
    IdentityState.unverified => (
      'Valida tu identidad para pedir viajes',
      'Por la seguridad de todos, un administrador de Ride comprueba que eres '
          'la persona de tu foto de perfil. Te pediremos 3 fotos de tu cara '
          'con la cámara.',
      'Ahora no',
      'Validar identidad',
      IdentityDialogChoice.validate,
    ),
    IdentityState.rejected => (
      'Corrige tu validación para pedir viajes',
      'Un administrador revisó tus fotos y hay algo por corregir. Mira el '
          'motivo y envíalas de nuevo.',
      'Ahora no',
      'Corregir',
      IdentityDialogChoice.validate,
    ),
    IdentityState.inReview => (
      'Tus fotos están en revisión',
      'Podrás pedir viajes cuando un administrador las apruebe. Te avisaremos '
          'cuando termine.',
      'Entendido',
      'Ver estado',
      IdentityDialogChoice.validate,
    ),
    IdentityState.blocked => (
      'Tu validación está bloqueada',
      'Usaste los 3 intentos. Escríbenos por el chat de soporte para '
          'continuar.',
      'Ahora no',
      'Escribir a soporte',
      IdentityDialogChoice.support,
    ),
  };
  if (title == null) return null;
  return showDialog<IdentityDialogChoice>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, textAlign: TextAlign.center),
      content: SingleChildScrollView(
        child: Text(message, textAlign: TextAlign.center),
      ),
      actions: [
        DialogActions(
          cancel: cancel,
          action: action,
          onCancel: () => Navigator.of(ctx).pop(),
          onAction: () => Navigator.of(ctx).pop(choice),
        ),
      ],
    ),
  );
}
