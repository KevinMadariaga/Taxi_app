import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Tarjeta con las opciones separadas por líneas.
class AccountGroup extends StatelessWidget {
  const AccountGroup(this.options, {super.key});

  final List<Widget> options;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, option) in options.indexed) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: palette.borderSubtle),
            option,
          ],
        ],
      ),
    );
  }
}

class AccountOption extends StatelessWidget {
  const AccountOption({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.value,
    this.loading = false,
    this.highlighted = false,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// Valor actual, antes de la flecha.
  final String? value;
  final VoidCallback? onTap;
  final bool loading;

  /// Con los colores del botón principal: lo que se quiere promover.
  final bool highlighted;

  /// No se puede deshacer.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final titleColor = danger
        ? colors.error
        : highlighted
        ? Colors.white
        : palette.textPrimary;
    final detailColor = highlighted
        ? Colors.white.withValues(alpha: 0.8)
        : palette.textSecondary;

    final content = InkWell(
      onTap: loading ? null : onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 58),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(
                icon,
                size: 24,
                color: highlighted ? AppColores.primary : titleColor,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                    ),
                    if (subtitle case final subtitle?)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle,
                          // El motivo de un rechazo puede ser largo.
                          maxLines: 5,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: detailColor),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (value case final value?) ...[
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: detailColor,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              if (loading)
                SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: titleColor,
                  ),
                )
              else
                Icon(Icons.chevron_right_rounded, size: 22, color: detailColor),
            ],
          ),
        ),
      ),
    );
    if (!highlighted) return content;
    return Ink(
      decoration: BoxDecoration(
        color: colors.primary,
        border: Border.all(color: colors.primaryBorder, width: 2),
        // En oscuro el borde ámbar toca la esquina de la tarjeta.
        borderRadius: BorderRadius.circular(15),
      ),
      child: content,
    );
  }
}
