import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/core/widgets/verified_badge.dart';

/// Estado de "Validar identidad" (004 RF-25); `null` mientras carga.
String? identityLabel(IdentityState? state) => switch (state) {
  null => null,
  IdentityState.unverified => 'Sin validar',
  IdentityState.inReview => 'En revisión',
  IdentityState.rejected => 'Por corregir',
  IdentityState.blocked => 'Bloqueada',
  IdentityState.verified => 'Validada',
};

/// Cuadro "Validar identidad" en la cuenta del cliente, hasta que lo validan:
/// después queda la insignia, y la autorización se retira desde Ajustes.
class IdentityCard extends StatefulWidget {
  const IdentityCard({
    super.key,
    required this.identity,
    required this.onTap,
    this.reveal = false,
  });

  final IdentityState identity;
  final VoidCallback onTap;

  /// Se desplaza hasta quedar a la vista la primera vez que aparece.
  final bool reveal;

  @override
  State<IdentityCard> createState() => _IdentityCardState();
}

class _IdentityCardState extends State<IdentityCard> {
  @override
  void initState() {
    super.initState();
    if (widget.reveal) _reveal();
  }

  // Cuenta ya pudo estar abierta cuando tocan el globo del inicio.
  @override
  void didUpdateWidget(IdentityCard old) {
    super.didUpdateWidget(old);
    if (widget.reveal && !old.reveal) _reveal();
  }

  void _reveal() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.4,
        duration: const Duration(milliseconds: 300),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final identity = widget.identity;
    final (message, progress) = switch (identity) {
      IdentityState.unverified => (
        'Toma 3 fotos de tu cara para comprobar que eres la persona de tu '
            'foto de perfil.',
        0.0,
      ),
      IdentityState.inReview => (
        'Un administrador está revisando tus fotos.',
        0.5,
      ),
      IdentityState.rejected => (
        'Revisa qué corregir y envía tus fotos de nuevo.',
        0.0,
      ),
      IdentityState.blocked => (
        'Escríbenos por el chat de soporte para continuar.',
        null,
      ),
      IdentityState.verified => (
        'Comprobamos que eres la persona de tu foto de perfil.',
        1.0,
      ),
    };
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: controlColors(context).border, width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Validar identidad',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.35,
                        color: palette.textSecondary,
                      ),
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 12),
                      ExcludeSemantics(
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(99),
                          color: VerifiedBadge.color,
                          backgroundColor: palette.grey200,
                        ),
                      ),
                    ],
                    if (identityLabel(identity) case final label?) ...[
                      const SizedBox(height: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
