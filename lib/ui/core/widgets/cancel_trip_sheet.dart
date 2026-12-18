import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/penalty.dart';

import 'dialog_actions.dart';

/// Motivos de cancelación. Se guardan tal cual en la solicitud.
const driverCancelReasons = [
  'El cliente no aparece',
  'El cliente pidió cancelar',
  'Dirección incorrecta o inaccesible',
  'Problema con el vehículo',
  'Otro motivo',
];

/// Con el pasajero a bordo, camino al destino.
const driverOnBoardCancelReasons = [
  'El cliente pidió cancelar',
  'Destino incorrecto o inaccesible',
  'Problema con el vehículo',
  'No me siento seguro',
  'Otro motivo',
];
const clientOnBoardCancelReasons = [
  'Cambié de planes',
  'El conductor va por otra ruta',
  'Problema con el vehículo',
  'No me siento seguro',
  'Otro motivo',
];

const onBoardPenaltyNotice =
    'Si cancelas ahora, tendrás una penalización del 10 % en tu próximo '
    'servicio.';

/// El aviso de la penalización al cancelar en ruta.
String onBoardCancelNotice(
  OnBoardCancel cancel, {
  required bool forDriver,
}) => switch (cancel) {
  OnBoardCancel.charge => onBoardPenaltyNotice,
  OnBoardCancel.warning =>
    'Esta vez no se cobra. Si vuelves a cancelar un viaje en ruta, '
        '${forDriver ? 'en tu próximo servicio cobrarás 10 % menos' : 'tu próximo servicio costará 10 % más'}.',
  OnBoardCancel.alreadyOwes =>
    'Ya tienes una penalización pendiente: esta cancelación no suma otra.',
};

/// Por qué cancela; `null` si cerró la hoja.
Future<String?> showCancelReasonSheet(
  BuildContext context,
  List<String> reasons,
) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _CancelReasonSheet(reasons),
);

/// Última pregunta antes de cancelar. `true` si confirmó.
Future<bool> confirmCancelTrip(
  BuildContext context, {
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('¿Cancelar el viaje?', textAlign: TextAlign.center),
        content: Text(message, textAlign: TextAlign.center),
        actions: [
          DialogActions(
            danger: true,
            cancel: 'No, seguir',
            action: 'Sí, cancelar',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    ) ??
    false;

class _CancelReasonSheet extends StatelessWidget {
  const _CancelReasonSheet(this.reasons);

  final List<String> reasons;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '¿Por qué cancelas el viaje?',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 12),
            for (final reason in reasons)
              ListTile(
                minTileHeight: 52,
                title: Text(
                  reason,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.textSecondary,
                ),
                onTap: () => Navigator.pop(context, reason),
              ),
          ],
        ),
      ),
    );
  }
}
