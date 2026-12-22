import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Alerta "Validar identidad" del inicio del conductor (002 RF-6): sale cada
/// vez que entra mientras no esté validado, con el motivo y cómo seguir. Va
/// aparte del aviso de saldo y de la pausa. Validado no muestra nada.
/// [commissionMode]: desde la entrada en vigor sin validar no recibe; antes
/// solo no puede aceptar (002 RF-47).
class IdentityStatusBanner extends StatelessWidget {
  const IdentityStatusBanner({
    super.key,
    required this.state,
    required this.commissionMode,
    required this.onTap,
  });

  final IdentityState state;
  final bool commissionMode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, title, message, action) = switch (state) {
      IdentityState.verified => (null, '', '', ''),
      IdentityState.unverified when !commissionMode => (
        Icons.verified_user_outlined,
        'Valida tu identidad',
        'La necesitas para aceptar solicitudes. Un administrador comprobará '
            'que eres la persona de tu foto de perfil.',
        'Empezar',
      ),
      IdentityState.unverified => (
        Icons.verified_user_outlined,
        'Validar identidad',
        'Aún no recibes solicitudes: un administrador debe comprobar que eres '
            'la persona de tu foto de perfil.',
        'Empezar',
      ),
      IdentityState.rejected => (
        Icons.verified_user_outlined,
        'Validar identidad',
        commissionMode
            ? 'Aún no recibes solicitudes: revisa qué corregir y envía tus '
                  'fotos de nuevo.'
            : 'Revisa qué corregir y envía tus fotos de nuevo. Sin la '
                  'validación no puedes aceptar solicitudes.',
        'Corregir',
      ),
      IdentityState.inReview => (
        Icons.hourglass_top_rounded,
        'Identidad en revisión',
        commissionMode
            ? 'Aún no recibes solicitudes: un administrador está revisando '
                  'tus fotos.'
            : 'Un administrador está revisando tus fotos. Podrás aceptar '
                  'solicitudes cuando las apruebe.',
        'Ver',
      ),
      IdentityState.blocked => (
        Icons.lock_outline_rounded,
        'Validación bloqueada',
        commissionMode
            ? 'Aún no recibes solicitudes: escríbenos por el chat de soporte '
                  'para continuar.'
            : 'Escríbenos por el chat de soporte para continuar. Sin la '
                  'validación no puedes aceptar solicitudes.',
        'Ver',
      ),
    };
    if (icon == null) return const SizedBox.shrink();
    final palette = context.palette;
    return Material(
      color: palette.surface,
      elevation: 3,
      shadowColor: Colors.black26,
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
                onPressed: onTap,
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
