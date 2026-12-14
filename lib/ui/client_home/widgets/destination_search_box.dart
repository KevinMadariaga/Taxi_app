import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Botón "¿A dónde vamos?" con aspecto de campo de búsqueda: al tocarlo se
/// elige el destino.
class DestinationSearchBox extends StatelessWidget {
  const DestinationSearchBox({
    super.key,
    required this.onTap,
    this.isTablet = false,
  });

  final VoidCallback onTap;
  final bool isTablet;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final radius = BorderRadius.circular(16);
    return Semantics(
      button: true,
      label: '¿A dónde vamos? Elegir destino',
      child: Material(
        color: palette.grey100,
        borderRadius: radius,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 17.h),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  size: 26,
                  color: AppColores.primary,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    '¿A dónde vamos?',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: isTablet ? 19 : 18,
                      fontWeight: FontWeight.w700,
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
