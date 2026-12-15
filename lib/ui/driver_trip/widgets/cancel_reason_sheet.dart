import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Se guardan tal cual en la solicitud.
const cancelReasons = [
  'El cliente no aparece',
  'El cliente pidió cancelar',
  'Dirección incorrecta o inaccesible',
  'Problema con el vehículo',
  'Otro motivo',
];

/// Por qué cancela el conductor; `null` si cerró la hoja.
Future<String?> showCancelReasonSheet(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const _CancelReasonSheet(),
    );

class _CancelReasonSheet extends StatelessWidget {
  const _CancelReasonSheet();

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
            for (final reason in cancelReasons)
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
