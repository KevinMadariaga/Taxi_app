import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

import 'ride_services.dart';

/// "Elige tu vehículo": los servicios principales. Tocar uno abre la búsqueda de
/// destino con ese vehículo ya elegido.
class ForYouSection extends StatelessWidget {
  const ForYouSection({
    super.key,
    required this.onSelect,
    required this.onSeeAll,
  });

  final ValueChanged<VehicleType> onSelect;

  /// Lleva a la pestaña "Servicios".
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: onSeeAll,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Elige tu vehículo',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    // Fijo: con `.sp` en tablet pasaba de 40 px.
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: palette.textPrimary,
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 10.h),
        Wrap(
          spacing: 20,
          runSpacing: 12,
          children: [
            for (final type in VehicleType.values)
              _ServiceTile(type: type, onTap: () => onSelect(type)),
          ],
        ),
      ],
    );
  }
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile({required this.type, required this.onTap});

  final VehicleType type;
  final VoidCallback onTap;

  static const _circle = 84.0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final price = type.startingPrice();
    return Semantics(
      button: true,
      label: '${type.serviceName}, desde $price',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: _circle + 8,
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Material(
                    color: palette.grey100,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onTap,
                      child: SizedBox.square(
                        dimension: _circle,
                        child: Center(
                          child: Image.asset(
                            type.serviceImage,
                            width: 52,
                            height: 52,
                            // 52 px × densidad 3.
                            cacheWidth: 156,
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Precio como etiqueta sobre el borde del círculo.
                  Positioned(
                    top: -6,
                    right: -10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColores.primary,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: palette.surface, width: 2),
                      ),
                      // Oscuro sobre el naranja: el blanco no llega a 4.5:1.
                      child: Text(
                        price,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColores.ink900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 8.h),
              Text(
                type.serviceName,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: palette.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
