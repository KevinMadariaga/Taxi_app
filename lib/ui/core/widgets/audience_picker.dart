import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/promotion.dart';

/// Elegir a quién le sale un anuncio o una promoción.
/// Público de la promoción. Tres cards con el ícono arriba y el text
/// abajo (el text se achica antes que cortarse); en un ancho muy angosto
/// se apilan como filas para que "Conductores" siempre se lea completo.
class AudiencePicker extends StatelessWidget {
  const AudiencePicker({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final PromotionAudience value;
  final ValueChanged<PromotionAudience>? onChanged;

  static const _options = [
    (PromotionAudience.clients, Icons.person_rounded, 'Clientes'),
    (PromotionAudience.drivers, Icons.local_taxi_rounded, 'Conductores'),
    (PromotionAudience.everyone, Icons.groups_rounded, 'Todos'),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final stacked = c.maxWidth < 300;
        final cards = [
          for (final (a, icon, text) in _options)
            _AudienceOption(
              icon: icon,
              text: text,
              selected: value == a,
              stackedRow: stacked,
              onTap: onChanged == null ? null : () => onChanged!(a),
            ),
        ];
        if (stacked) {
          return Column(
            children: [
              for (final t in cards)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: t),
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: cards[i]),
            ],
          ],
        );
      },
    );
  }
}

class _AudienceOption extends StatelessWidget {
  const _AudienceOption({
    required this.icon,
    required this.text,
    required this.selected,
    required this.stackedRow,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final bool selected;
  final bool stackedRow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final controls = controlColors(context);
    final color = selected ? controls.primaryBorder : controls.border;
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          color: selected ? Colors.white : palette.textPrimary,
        ),
      ),
    );
    final iconWidget = Icon(
      icon,
      color: selected ? AppColores.primary : palette.textSecondary,
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        // Elegida: con los colores del botón principal.
        color: selected ? controls.primary : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: color, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            // Área táctil mínima de 48 px.
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: stackedRow
                  ? Row(
                      children: [
                        iconWidget,
                        const SizedBox(width: 10),
                        Flexible(child: label),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [iconWidget, const SizedBox(height: 4), label],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
