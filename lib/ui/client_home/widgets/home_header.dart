import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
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
    this.address,
    this.locationKey,
    this.locationLink,
    this.isTablet = false,
  });

  final String clientName;
  final bool hasLocation;
  final bool isLocating;

  /// Abre la pantalla para cambiar el punto de recogida.
  final VoidCallback onLocationTap;

  /// Punto elegido a mano; `null` = el del GPS.
  final String? pickupName;

  /// Dirección que dio el GPS; `null` mientras se resuelve.
  final String? address;

  /// Para iluminar la ubicación en el recorrido.
  final Key? locationKey;

  /// Para colgar el globo debajo de la dirección.
  final LayerLink? locationLink;
  final bool isTablet;

  /// Primer nombre con mayúscula inicial ("ANA maría" → "Ana").
  static String greetingName(String fullName) {
    final first = fullName.trim().split(RegExp(r'\s+')).first;
    if (first.isEmpty) return '';
    return first[0].toUpperCase() + first.substring(1).toLowerCase();
  }

  /// Solo la calle o el lugar: "Calle 11 # 12-30, Centro" → "Calle 11 # 12-30".
  /// `null` si no hay dirección que mostrar.
  static String? shortAddress(String? address) {
    if (address == null || address == textoSinDireccion) return null;
    final parts = formatearDireccion(address).split(', ');
    final first = parts.first;
    if (first.isEmpty) return null;
    // El geocodificador a veces da antes solo el número ("12-30, Calle 11")
    // o la calle sin él ("Calle 11, Calle 11 # 12-30").
    final useSecond =
        parts.length > 1 &&
        (!first.contains(RegExp(r'\p{L}{2}', unicode: true)) ||
            parts[1].startsWith(first));
    return useSecond ? parts[1] : first;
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
                child: CompositedTransformTarget(
                  link: locationLink ?? LayerLink(),
                  child: _LocationStatus(
                    key: locationKey,
                    hasLocation: hasLocation,
                    isLocating: isLocating,
                    pickupName: pickupName,
                    address: shortAddress(address),
                    onTap: onLocationTap,
                  ),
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
        SizedBox(height: 14.h),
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

/// "Buscando ubicación…" mientras el GPS busca, la dirección cuando la hay
/// ("Ubicación actual" si aún no se conoce) y "Activar ubicación" (tocable) cuando no se pudo obtener.
class _LocationStatus extends StatelessWidget {
  const _LocationStatus({
    super.key,
    required this.hasLocation,
    required this.isLocating,
    required this.pickupName,
    required this.address,
    required this.onTap,
  });

  final bool hasLocation;
  final bool isLocating;
  final String? pickupName;
  final String? address;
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
            address ?? 'Ubicación actual',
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
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w800,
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
