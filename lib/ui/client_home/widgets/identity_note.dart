import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Nota fija del inicio del cliente mientras no esté validado (004 RF-37):
/// no se cierra, no es un diálogo y no tapa la búsqueda. [required]: la
/// exigencia está encendida ("hoy no puedes pedir"); apagada, "pronto".
/// Validado no muestra nada.
class IdentityNote extends StatelessWidget {
  const IdentityNote({
    super.key,
    required this.state,
    required this.required,
    required this.onValidate,
    required this.onSupport,
  });

  final IdentityState state;
  final bool required;

  /// "Validar identidad", "Corregir" y "Ver estado".
  final VoidCallback onValidate;

  /// "Escribir a soporte" (bloqueada).
  final VoidCallback onSupport;

  @override
  Widget build(BuildContext context) {
    final (icon, title, message, action) = switch (state) {
      IdentityState.verified => (null, '', '', ''),
      IdentityState.unverified => (
        Icons.verified_user_outlined,
        'Valida tu identidad',
        '${required ? 'La necesitas' : 'Pronto la necesitarás'} para pedir '
            'viajes. Un administrador comprobará que eres la persona de tu '
            'foto de perfil.',
        'Validar identidad',
      ),
      IdentityState.inReview => (
        Icons.hourglass_top_rounded,
        'Identidad en revisión',
        required
            ? 'Un administrador está revisando tus fotos. Podrás pedir viajes '
                  'cuando las apruebe.'
            : 'Un administrador está revisando tus fotos. Te avisaremos '
                  'cuando termine.',
        'Ver estado',
      ),
      IdentityState.rejected => (
        Icons.verified_user_outlined,
        'Corrige tu validación',
        'Revisa qué corregir y envía tus fotos de nuevo. '
            '${required ? 'Sin la validación no puedes pedir viajes.' : 'Pronto la necesitarás para pedir viajes.'}',
        'Corregir',
      ),
      IdentityState.blocked => (
        Icons.lock_outline_rounded,
        'Validación bloqueada',
        'Escríbenos por el chat de soporte para continuar. '
            '${required ? 'Sin la validación no puedes pedir viajes.' : 'Pronto la necesitarás para pedir viajes.'}',
        'Escribir a soporte',
      ),
    };
    if (icon == null) return const SizedBox.shrink();
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        // El botón va debajo: al lado del texto no cabe en un teléfono
        // pequeño con la letra ampliada.
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(icon, color: AppColores.primary),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        message,
                        style: TextStyle(
                          color: palette.textSecondary,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: AppButton(
                label: action,
                onPressed: state == IdentityState.blocked
                    ? onSupport
                    : onValidate,
                expand: false,
                height: 44,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
