import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Viaje terminado sin calificar: bloquea el inicio hasta que vaya a
/// calificarlo, por si salió de la app sin hacerlo.
Future<void> showPendingRatingDialog(
  BuildContext context, {
  required bool asDriver,
  required VoidCallback onRate,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) {
      final palette = ctx.palette;
      return PopScope(
        canPop: false,
        child: Dialog(
          backgroundColor: palette.surface,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColores.primary.withValues(alpha: 0.14),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.star_rounded,
                      color: AppColores.primary,
                      size: 30,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No olvides calificar tu última carrera',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    asDriver
                        ? '¿Cómo te fue con el pasajero? Solo toma unos '
                              'segundos.'
                        : '¿Cómo te fue con el conductor? Solo toma unos '
                              'segundos.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.4,
                      color: palette.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  AppButton(
                    label: 'Calificar ahora',
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      onRate();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
