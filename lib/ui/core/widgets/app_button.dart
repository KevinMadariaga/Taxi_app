import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Botón de Ride (estándar "Negro y ámbar"): el principal va casi negro con
/// texto blanco e ícono ámbar; el secundario, con borde y fondo de superficie.
///
/// Usarlo en vez de `ElevatedButton`/`OutlinedButton` sueltos para que todas
/// las pantallas tengan el mismo alto, radio, tipografía y carga.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.leading,
    this.badgeCount = 0,
    this.expand = true,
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

  /// Ícono antes del texto, para las acciones del viaje.
  final IconData? leading;

  /// Pendientes (mensajes sin leer) sobre [leading]; 0 no muestra nada.
  final int badgeCount;

  /// `false` = del ancho del texto, para ir al lado de otra cosa.
  final bool expand;

  /// Muestra la carga dentro del botón y lo deshabilita.
  final bool loading;
  final bool secondary;

  /// Sobre fondo oscuro fijo (editor de fotos): no depende del tema del
  /// teléfono, así que el botón tampoco.
  final bool dark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null && !loading;
    final colors = controlColors(context);
    final foreground = secondary && !dark ? palette.textPrimary : Colors.white;
    // Cargando conserva sus colores: gris parecería que dejó de funcionar.
    final dimmed = onPressed == null && !loading;
    final primaryBorder = dark ? AppColores.primary : colors.primaryBorder;
    final primaryFill = dark ? AppColores.ink700 : colors.primary;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
    );
    // El del tema ocupa todo el ancho: con `expand: false` no se notaba.
    const minimumSize = Size(64, 44);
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
                  if (leading != null) ...[
                    Badge.count(
                      count: badgeCount,
                      isLabelVisible: badgeCount > 0,
                      backgroundColor: AppColores.error,
                      textColor: Colors.white,
                      child: Icon(
                        leading,
                        size: 20,
                        color: secondary || dimmed ? null : AppColores.primary,
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Text(label, style: textStyle),
                  if (icon != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      icon,
                      size: 20,
                      color: secondary || dimmed ? null : AppColores.primary,
                    ),
                  ],
                ],
              ),
            ),
    );

    return SizedBox(
      width: expand ? double.infinity : null,
      height: height,
      child: secondary
          ? OutlinedButton(
              onPressed: enabled ? onPressed : null,
              style: OutlinedButton.styleFrom(
                minimumSize: minimumSize,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                foregroundColor: foreground,
                backgroundColor: dark
                    ? Colors.white10
                    // En oscuro, `surface` es el fondo de las hojas: el botón
                    // no se distinguía.
                    : (isDark ? palette.grey200 : palette.surface),
                side: BorderSide(
                  color: dark ? Colors.white38 : colors.border,
                  width: 1.5,
                ),
                shape: shape,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: enabled ? onPressed : null,
              style: ElevatedButton.styleFrom(
                minimumSize: minimumSize,
                backgroundColor: primaryFill,
                foregroundColor: foreground,
                disabledBackgroundColor: dimmed ? colors.disabled : primaryFill,
                disabledForegroundColor: dimmed
                    ? colors.onDisabled
                    : foreground,
                side: dimmed
                    ? BorderSide.none
                    : BorderSide(color: primaryBorder, width: 2),
                elevation: 0,
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}
