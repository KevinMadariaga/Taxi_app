import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Botón de Ride para pantallas nuevas: el principal va en el color de marca
/// con texto negro; el secundario, con borde y fondo de superficie.
///
/// Usarlo en vez de `ElevatedButton`/`OutlinedButton` sueltos para que todas
/// las pantallas tengan el mismo alto, radio, tipografía y carga.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
    this.secondary = false,
    this.dark = false,
    this.height = 54,
  });

  final String label;

  /// `null` = deshabilitado.
  final VoidCallback? onPressed;

  /// Ícono después del texto (ej. flecha de "Continuar").
  final IconData? icon;

  /// Muestra la carga dentro del botón y lo deshabilita.
  final bool loading;
  final bool secondary;

  /// Sobre fondo oscuro fijo (editor de fotos): el secundario va en blanco.
  final bool dark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null && !loading;
    final Color foreground = secondary
        ? (dark ? Colors.white : palette.textPrimary)
        : Colors.black;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    const textStyle = TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800);

    final child = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: loading
          ? SizedBox(
              key: const ValueKey('loading'),
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: foreground,
              ),
            )
          : FittedBox(
              key: ValueKey(label),
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: textStyle),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(icon, size: 20),
                  ],
                ],
              ),
            ),
    );

    return SizedBox(
      width: double.infinity,
      height: height,
      child: secondary
          ? OutlinedButton(
              onPressed: enabled ? onPressed : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: foreground,
                backgroundColor: dark
                    ? Colors.white10
                    // En oscuro, `surface` es el fondo de las hojas: el botón
                    // no se distinguía.
                    : (isDark ? palette.grey200 : palette.surface),
                side: BorderSide(
                  color: dark
                      ? Colors.white38
                      : (isDark ? palette.grey600 : palette.grey300),
                  width: 1.4,
                ),
                shape: shape,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: enabled ? onPressed : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColores.buttonPrimary,
                foregroundColor: foreground,
                disabledBackgroundColor: AppColores.buttonPrimary.withValues(
                  alpha: 0.6,
                ),
                disabledForegroundColor: foreground.withValues(alpha: 0.7),
                elevation: 0,
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}
