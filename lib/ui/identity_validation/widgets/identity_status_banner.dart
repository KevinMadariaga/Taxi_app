import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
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
    return StatusBanner(
      notice: (icon: icon, title: title, message: message, action: action),
      onTap: onTap,
    );
  }
}

/// Icono, título, texto y botón de un aviso fijo; sin botón, `action` es
/// `null`.
typedef StatusNotice = ({
  IconData icon,
  String title,
  String message,
  String? action,
});

/// "Modo conductor y Cuenta" (004 RF-25): el registro de conductor por
/// enviar, en revisión o por corregir; `null` en los demás estados.
StatusNotice? registrationNotice(RegistrationState state, {String? reason}) =>
    switch (state) {
      RegistrationState.unconfirmed => (
        icon: Icons.assignment_outlined,
        title: 'Envía tu registro de conductor',
        message:
            'Para recibir y aceptar viajes, registra tus datos, tu vehículo y '
            'su tarjeta de propiedad. Un administrador lo revisará.',
        action: 'Enviar registro',
      ),
      RegistrationState.pending => (
        icon: Icons.hourglass_top_rounded,
        title: 'Tu registro de conductor está en revisión',
        message:
            'Un administrador revisará tus datos, tu vehículo y tu tarjeta de '
            'propiedad. Te avisaremos cuando termine.',
        action: null,
      ),
      RegistrationState.rejected => (
        icon: Icons.assignment_late_outlined,
        title: 'Revisa tu registro de conductor',
        message: _fix(reason),
        action: 'Corregir registro',
      ),
      RegistrationState.none ||
      RegistrationState.approved ||
      RegistrationState.blocked => null,
    };

/// "Modo conductor" (004 RF-25, RF-41): la tarjeta del vehículo en uso.
/// [state] `none` también cuando la aprobada ya no es la de la placa del
/// perfil. [requiresCard]: la exigencia encendida. [commissionMode]: desde la
/// entrada en vigor dice "recibir"; antes, "aceptar".
StatusNotice cardNotice({
  required CardState state,
  required String vehicleType,
  required bool requiresCard,
  required bool commissionMode,
  String? reason,
}) {
  final vehicle = vehicleType == 'moto' ? 'moto' : 'carro';
  final work = commissionMode ? 'recibir' : 'aceptar';
  final working = commissionMode ? 'recibiendo' : 'aceptando';
  return switch (state) {
    CardState.inReview => (
      icon: Icons.hourglass_top_rounded,
      title: 'Tarjeta en revisión',
      message: requiresCard
          ? 'Podrás $work solicitudes con este vehículo cuando un '
                'administrador la apruebe.'
          : 'Un administrador la revisará. Mientras tanto sigues $working '
                'solicitudes.',
      action: null,
    ),
    CardState.rejected => (
      icon: Icons.badge_outlined,
      title: 'Revisa tu tarjeta de propiedad',
      message: '${_fix(reason)} Toma las fotos de nuevo.',
      action: 'Subir de nuevo',
    ),
    CardState.none || CardState.approved => (
      icon: Icons.badge_outlined,
      title: 'Sube la tarjeta de propiedad',
      message: requiresCard
          ? 'Sube la tarjeta de propiedad de tu $vehicle para $work '
                'solicitudes.'
          : 'Sube la tarjeta de propiedad de tu $vehicle para seguir '
                '$working solicitudes. Pronto será obligatoria.',
      action: 'Subir tarjeta',
    ),
  };
}

String _fix(String? reason) {
  final text = (reason ?? '').trim();
  return text.isEmpty
      ? 'Un administrador encontró algo por corregir.'
      : 'Un administrador encontró algo por corregir: '
            '${text.endsWith('.') ? text.substring(0, text.length - 1) : text}.';
}

/// Aviso fijo del inicio del conductor y de Cuenta. El botón va debajo: al
/// lado del texto no cabe en un teléfono pequeño con la letra ampliada.
class StatusBanner extends StatelessWidget {
  const StatusBanner({super.key, required this.notice, this.onTap});

  final StatusNotice notice;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final action = notice.action;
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Icon(notice.icon, color: AppColores.primary),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        notice.title,
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w800,
                          fontSize: 15.5,
                        ),
                      ),
                      Text(
                        notice.message,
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
            if (action != null)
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
