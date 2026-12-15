import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';

/// Botón de emergencia del viaje: confirma y llama al 123.
class SosButton extends StatelessWidget {
  const SosButton({super.key, required this.onCall});

  /// Abre el marcador; `false` si no se pudo.
  final Future<bool> Function() onCall;

  Future<void> _confirm(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColores.error.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.phone_in_talk_rounded,
                color: context.palette.errorText,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Llamar a emergencias',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: const Text(
          '¿Deseas llamar al 123 (Policía Nacional de Colombia)?',
          style: TextStyle(fontSize: 15),
        ),
        actions: [
          DialogActions(
            danger: true,
            action: 'Llamar al 123',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || await onCall()) return;
    // En una emergencia, un botón que no hace nada es lo peor: se dice el
    // número para marcarlo a mano.
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo abrir el marcador. Llama manualmente al 123.',
        ),
        duration: Duration(seconds: 6),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Llamar al 123 — Emergencias',
      child: Material(
        color: AppColores.danger,
        shape: const CircleBorder(),
        elevation: 6,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _confirm(context),
          child: const SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: Text(
                'SOS',
                style: TextStyle(
                  color: AppColores.textWhite,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
