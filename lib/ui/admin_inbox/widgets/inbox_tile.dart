import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/stars.dart';

/// Un reporte, chat o sugerencia en la bandeja. Lo no revisado va resaltado
/// con [accent].
class InboxTile extends StatelessWidget {
  const InboxTile({
    super.key,
    required this.icon,
    required this.accent,
    required this.unread,
    required this.title,
    required this.when,
    required this.onTap,
    this.lines = const [],
    this.stars = 0,
  });

  final IconData icon;
  final Color accent;
  final bool unread;
  final String title;
  final String when;
  final List<String> lines;
  final int stars;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: unread
          ? Color.alphaBlend(accent.withValues(alpha: 0.07), palette.surface)
          : palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: unread ? accent.withValues(alpha: 0.35) : palette.borderSubtle,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: unread
                      ? accent.withValues(alpha: 0.16)
                      : palette.grey200,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  color: unread ? accent : palette.textSecondary,
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: unread ? FontWeight.w800 : FontWeight.w600,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (stars > 0) Stars(value: stars.toDouble(), size: 14),
                    for (final line in lines)
                      Text(
                        line,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: unread
                              ? palette.textPrimary
                              : palette.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  if (when.isNotEmpty)
                    Text(
                      when,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.textSecondary,
                      ),
                    ),
                  if (unread)
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
