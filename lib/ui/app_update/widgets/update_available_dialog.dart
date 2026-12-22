import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/app_update.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';

import 'mandatory_update_screen.dart';

/// Actualización opcional (diseño C): tarjeta flotante. `true` si va a
/// actualizar; atrás, tocar fuera y "Más tarde" la cierran. La obligatoria es
/// `showMandatoryUpdate`.
Future<bool> showUpdateDialog(BuildContext context, AppUpdate update) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => _UpdateCard(
        update: update,
        onClose: (accepted) => Navigator.of(ctx).pop(accepted),
      ),
    ) ??
    false;

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({required this.update, required this.onClose});

  final AppUpdate update;
  final ValueChanged<bool> onClose;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      constraints: const BoxConstraints(maxWidth: 400),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: palette.brandChipBackground,
              child: const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    RideWordmark(size: 26),
                    Center(child: UpdateIllustration(height: 120)),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
              child: Column(
                children: [
                  Text(
                    update.title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    update.message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  DialogActions(
                    action: 'Actualizar',
                    cancel: 'Más tarde',
                    onAction: () => onClose(true),
                    onCancel: () => onClose(false),
                  ),
                  const SizedBox(height: 12),
                  UpdateVersionLine(update: update),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
