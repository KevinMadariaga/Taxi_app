import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/fare_rules.dart';

import 'ride_services.dart';

/// Pestaña "Servicios": cada vehículo con su foto y precio base. Tocar
/// uno abre la búsqueda de destino con ese vehículo elegido.
class ServicesTab extends StatelessWidget {
  const ServicesTab({super.key, required this.onSelect});

  final ValueChanged<VehicleType> onSelect;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isTablet = MediaQuery.sizeOf(context).width >= 600;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            isTablet ? 32 : 20,
            24,
            isTablet ? 32 : 20,
            // Alto de la barra flotante (extendBody) + aire.
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          children: [
            Text(
              'Servicios',
              style: TextStyle(
                fontSize: isTablet ? 30 : 27,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.4,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Elige cómo quieres moverte por Ocaña.',
              style: TextStyle(fontSize: 14.sp, color: palette.textSecondary),
            ),
            SizedBox(height: 20.h),
            for (final type in VehicleType.values) ...[
              _ServiceCard(type: type, onTap: () => onSelect(type)),
              const SizedBox(height: 12),
            ],
            Text(
              isNightRate()
                  ? 'Precios con tarifa nocturna (6:00 p. m. a 6:00 a. m.). '
                        'El valor final sube con la distancia del viaje.'
                  : 'El valor final sube con la distancia del viaje y es '
                        'mayor de 6:00 p. m. a 6:00 a. m.',
              style: TextStyle(
                fontSize: 12.5.sp,
                height: 1.35,
                color: palette.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.type, required this.onTap});

  final VehicleType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.grey100,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.surface,
                  shape: BoxShape.circle,
                ),
                child: Image.asset(
                  type.serviceImage,
                  width: 42,
                  height: 42,
                  cacheWidth: 126,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.serviceName,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Desde ${type.startingPrice()}',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      type.serviceDescription,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        height: 1.3,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
