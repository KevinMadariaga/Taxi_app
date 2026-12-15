import 'package:flutter/material.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Los tres únicos estilos de botón válidos para pantallas de viaje
/// (conductor/pasajero) — reemplaza estilos inline sueltos por pantalla.
/// Un solo botón [RidePrimaryButton] por pantalla: el que hace avanzar el
/// viaje. Todo lo demás es [RideSecondaryButton] o [RidePillButton].
class RidePrimaryButton extends StatelessWidget {
  const RidePrimaryButton({
    super.key,
    required this.text,
    this.icon,
    required this.onPressed,
    this.isLoading = false,
  });

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || isLoading;
    final colors = controlColors(context);
    // Cargando conserva sus colores; bloqueado va en gris.
    final dimmed = onPressed == null && !isLoading;
    final contenido = dimmed ? colors.onDisabled : Colors.white;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: disabled ? null : onPressed,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          side: dimmed
              ? BorderSide.none
              : BorderSide(color: colors.primaryBorder, width: 2),
          backgroundColor: colors.primary,
          disabledBackgroundColor: dimmed ? colors.disabled : colors.primary,
        ),
        child: isLoading
            ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: contenido,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 20,
                      color: dimmed ? contenido : AppColores.primary,
                    ),
                    const SizedBox(width: 8),
                  ],
                  // `Flexible` (no `Expanded`): un label corto se queda a su
                  // ancho natural y centrado junto al ícono; uno largo (esta
                  // acción cambia de texto según la fase — "Ya llegué",
                  // "Acércate para terminar el viaje"...) se achica en vez
                  // de desbordar el botón en pantallas angostas.
                  Flexible(
                    child: Text(
                      text,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: contenido,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class RideSecondaryButton extends StatelessWidget {
  const RideSecondaryButton({
    super.key,
    required this.text,
    this.icon,
    required this.onPressed,
    this.badgeCount = 0,
  });

  final String text;
  final IconData? icon;
  final VoidCallback? onPressed;

  /// Cantidad a mostrar en la burbuja roja sobre [icon] (p.ej. mensajes sin
  /// leer). `0` no dibuja nada.
  final int badgeCount;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: 44,
      child: Material(
        color: isDark ? palette.grey200 : palette.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: controlColors(context).border,
                width: 1.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(icon, size: 18, color: palette.textPrimary),
                      if (badgeCount > 0)
                        Positioned(
                          top: -5,
                          right: -6,
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            constraints: const BoxConstraints(
                              minWidth: 14,
                              minHeight: 14,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColores.error,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              badgeCount > 9 ? '9+' : '$badgeCount',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                height: 1,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  text,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: palette.textPrimary,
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

class RidePillButton extends StatelessWidget {
  const RidePillButton({
    super.key,
    required this.text,
    required this.onPressed,
  });

  final String text;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      height: 44,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: controlColors(context).border,
                width: 1.5,
              ),
            ),
            child: Text(
              text,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
                color: palette.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
