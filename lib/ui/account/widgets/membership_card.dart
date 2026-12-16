import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';

/// Estado de la membresía del conductor.
class MembershipCard extends StatelessWidget {
  const MembershipCard({super.key, required this.driver, required this.onTap});

  final DriverProfile driver;
  final VoidCallback onTap;

  String get _detail {
    if (!driver.membershipActive) return 'Actívala para recibir viajes';
    final days = driver.membershipExpiresAt
        ?.difference(DateTime.now())
        .inDays
        .clamp(0, 9999);
    return switch (days) {
      null => 'Puedes recibir viajes',
      0 => 'Vence en menos de un día',
      1 => 'Te queda 1 día',
      final days => 'Te quedan $days días',
    };
  }

  @override
  Widget build(BuildContext context) {
    final isActive = driver.membershipActive;
    final palette = context.palette;
    return Material(
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isActive
            ? BorderSide(color: palette.borderSubtle)
            : const BorderSide(color: AppColores.error, width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              Icon(
                isActive ? Icons.check_circle_rounded : Icons.error_rounded,
                size: 26,
                color: isActive ? AppColores.success : AppColores.error,
              ),
              const SizedBox(width: 12),
              Expanded(
                // Con letra grande el detalle baja a otra línea.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    Text(
                      isActive ? 'Membresía activa' : 'Membresía inactiva',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                    Text(
                      _detail,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
