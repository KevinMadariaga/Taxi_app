import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';

/// Una persona en las listas del administrador: foto, nombre, un dato y, a la
/// derecha o debajo, en qué va.
class ManagedUserTile extends StatelessWidget {
  const ManagedUserTile({
    super.key,
    required this.user,
    required this.detail,
    required this.onTap,
    this.tag,
    this.trailing,
  });

  final ManagedUser user;
  final String detail;
  final VoidCallback onTap;
  final Widget? tag;

  /// Reemplaza la flecha.
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          spacing: 12,
          children: [
            PartyAvatar(
              name: user.name,
              photoUrl: user.profile.photoUrl,
              radius: 23,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: palette.textSecondary,
                      ),
                    ),
                  if (tag != null)
                    Padding(padding: const EdgeInsets.only(top: 5), child: tag),
                ],
              ),
            ),
            trailing ??
                Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta corta con el estado de alguien.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, this.color});

  final String text;

  /// `null` = gris, sin nada que atender.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = this.color ?? palette.textSecondary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: palette.textPrimary,
        ),
      ),
    );
  }
}
