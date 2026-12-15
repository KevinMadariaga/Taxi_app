import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Pestañas del inicio del conductor. Botones altos y la pestaña elegida en
/// el color de marca: se usa de reojo, con el teléfono en el soporte.
class DriverBottomBar extends StatelessWidget {
  const DriverBottomBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  static const home = 0;
  static const trips = 1;
  static const comments = 2;
  static const account = 3;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Inicio'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Viajes'),
    (
      Icons.chat_bubble_outline_rounded,
      Icons.chat_bubble_rounded,
      'Comentarios',
    ),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Cuenta'),
  ];

  final int selectedIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Row(
                children: [
                  for (final (i, (icon, selectedIcon, label)) in _items.indexed)
                    Expanded(
                      child: _Item(
                        icon: i == selectedIndex ? selectedIcon : icon,
                        label: label,
                        selected: i == selectedIndex,
                        onTap: () => onTap(i),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  width: 64,
                  height: 34,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColores.primary
                        : AppColores.primary.withValues(alpha: 0),
                    borderRadius: BorderRadius.circular(17),
                  ),
                  child: Icon(
                    icon,
                    size: 26,
                    color: selected ? AppColores.ink900 : palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      color: selected
                          ? palette.textPrimary
                          : palette.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
