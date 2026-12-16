import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';

/// `true` si va a actualizar. La obligatoria no se puede cerrar de otra forma.
Future<bool> showUpdateDialog(BuildContext context, AppUpdate update) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: update.canSkip,
      builder: (ctx) => PopScope(
        canPop: update.canSkip,
        child: _UpdateDialog(
          update: update,
          onClose: (accepted) => Navigator.of(ctx).pop(accepted),
        ),
      ),
    ) ??
    false;

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.update, required this.onClose});

  final AppUpdate update;
  final ValueChanged<bool> onClose;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 400),
      icon: const Icon(
        Icons.system_update_alt_rounded,
        color: AppColores.primary,
        size: 36,
      ),
      title: const Text('Nueva actualización', textAlign: TextAlign.center),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Hay una nueva versión de la app con mejoras de rendimiento, '
            'estabilidad y seguridad.',
            textAlign: TextAlign.center,
          ),
          if (update.storeVersion != null) ...[
            const SizedBox(height: 10),
            Text(
              'Versión disponible: ${update.storeVersion}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: palette.textSecondary,
              ),
            ),
          ],
          if (update.isMandatory && update.minimumRequiredVersion != null) ...[
            const SizedBox(height: 4),
            Text(
              'Esta actualización es obligatoria para continuar (mínimo '
              '${update.minimumRequiredVersion}).',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: palette.errorText,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (update.canSkip)
          DialogActions(
            action: 'Actualizar',
            cancel: 'Más tarde',
            onAction: () => onClose(true),
            onCancel: () => onClose(false),
          )
        else
          AppButton(label: 'Actualizar', onPressed: () => onClose(true)),
      ],
    );
  }
}
