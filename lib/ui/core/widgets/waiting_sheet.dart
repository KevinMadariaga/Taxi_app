import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Hoja de la espera en el punto de recogida, la misma para el cliente y el
/// conductor: cuánto queda y el botón para seguir.
class WaitingSheet extends StatelessWidget {
  const WaitingSheet({
    super.key,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
    this.secondsLeft,
    this.loading = false,
    this.error,
  });

  final String title;
  final String message;
  final String action;

  /// `null` = bloqueado.
  final VoidCallback? onAction;

  /// `null` = ya no hay cuenta atrás.
  final int? secondsLeft;
  final bool loading;

  /// La hoja tapa los avisos de la pantalla: el error va aquí.
  final String? error;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.grey300,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (secondsLeft != null) ...[
                Text(
                  _format(secondsLeft!),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: palette.infoText,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: palette.textSecondary),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.errorText,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              AppButton(label: action, loading: loading, onPressed: onAction),
            ],
          ),
        ),
      ),
    );
  }

  static String _format(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(safe ~/ 60)}:${two(safe % 60)}';
  }
}
