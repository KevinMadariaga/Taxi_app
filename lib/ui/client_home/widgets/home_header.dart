import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/campana_notificaciones.dart';

/// Estado de la ubicación arriba a la izquierda, la campana a la derecha y
/// debajo el saludo "Hola, Ana".
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.clientName,
    required this.hasLocation,
    required this.isLocating,
    required this.onLocationTap,
    this.pickupName,
    this.locationKey,
    this.isTablet = false,
  });

  final String clientName;
  final bool hasLocation;
  final bool isLocating;

  /// Abre la pantalla para cambiar el punto de recogida.
  final VoidCallback onLocationTap;

  /// Punto elegido a mano; `null` = "Ubicación actual" (GPS).
  final String? pickupName;

  /// Para iluminar la ubicación en el recorrido.
  final Key? locationKey;
  final bool isTablet;

  /// Primer nombre con mayúscula inicial ("ANA maría" → "Ana").
  static String greetingName(String fullName) {
    final first = fullName.trim().split(RegExp(r'\s+')).first;
    if (first.isEmpty) return '';
    return first[0].toUpperCase() + first.substring(1).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final name = greetingName(clientName);
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // `Expanded` (no `Flexible` + `Spacer`): con los dos, el texto solo
        // tenía la mitad del ancho y "Buscando ubicación…" salía cortado.
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _LocationStatus(
                  key: locationKey,
                  hasLocation: hasLocation,
                  isLocating: isLocating,
                  pickupName: pickupName,
                  onTap: onLocationTap,
                ),
              ),
            ),
            // 40 px en vez de los 48 de Material: el alto extra dejaba un
            // hueco entre la barra de estado y "Ubicación actual".
            IconButtonTheme(
              data: IconButtonThemeData(
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  padding: const EdgeInsets.all(8),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              child: const CampanaNotificaciones(),
            ),
          ],
        ),
        SizedBox(height: 2.h),
        Text(
          'Hola${name.isNotEmpty ? ", $name" : ""}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: isTablet ? 30 : 27,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
            color: palette.textPrimary,
          ),
        ),
      ],
    );
  }
}

/// "Buscando ubicación…" mientras el GPS busca, "Ubicación actual" cuando
/// la hay y "Activar ubicación" (tocable) cuando no se pudo obtener.
class _LocationStatus extends StatelessWidget {
  const _LocationStatus({
    super.key,
    required this.hasLocation,
    required this.isLocating,
    required this.pickupName,
    required this.onTap,
  });

  final bool hasLocation;
  final bool isLocating;
  final String? pickupName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (Widget leading, String label) = isLocating
        ? (
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColores.primary,
              ),
            ),
            'Buscando ubicación…',
          )
        : pickupName != null
        ? (
            const Icon(
              Icons.place_rounded,
              size: 16,
              color: AppColores.primary,
            ),
            pickupName!,
          )
        : hasLocation
        ? (
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: AppColores.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColores.primary.withValues(alpha: 0.3),
                  width: 3,
                  strokeAlign: BorderSide.strokeAlignOutside,
                ),
              ),
            ),
            'Ubicación actual',
          )
        : (
            Icon(
              Icons.location_off_rounded,
              size: 16,
              color: palette.textSecondary,
            ),
            'Activar ubicación',
          );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w600,
                  color: palette.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 20,
              color: palette.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
