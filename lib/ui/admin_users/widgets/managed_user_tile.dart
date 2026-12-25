import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';

/// Una persona en las listas del administrador: foto, nombre, un dato y en
/// qué va, a la derecha o debajo si no cabe.
class ManagedUserTile extends StatelessWidget {
  const ManagedUserTile({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.detail,
    required this.onTap,
    this.tag,
  });

  final String name;
  final String photoUrl;
  final String detail;
  final VoidCallback onTap;
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Con la letra grande o en un teléfono angosto taparía el nombre.
            final beside =
                constraints.maxWidth /
                    MediaQuery.textScalerOf(context).scale(1) >
                300;
            return Row(
              spacing: 12,
              children: [
                PartyAvatar(name: name, photoUrl: photoUrl, radius: 23),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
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
                      if (tag != null && !beside)
                        Padding(
                          padding: const EdgeInsets.only(top: 5),
                          child: tag,
                        ),
                    ],
                  ),
                ),
                if (tag != null && beside)
                  tag!
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: palette.textSecondary,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Etiqueta corta con el estado de alguien.
class StatusTag extends StatelessWidget {
  const StatusTag(this.text, {super.key, this.color, this.icon});

  final String text;

  /// `null` = gris, sin nada que atender.
  final Color? color;
  final IconData? icon;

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 14, color: color),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sello verde de quien ya pasó la revisión.
class VerifiedTag extends StatelessWidget {
  const VerifiedTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => StatusTag(
    text,
    color: context.palette.successText,
    icon: Icons.verified_user_outlined,
  );
}
