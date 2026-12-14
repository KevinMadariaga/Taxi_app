import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';

/// Favoritos del cliente en una fila desplazable. Sin favoritos no se
/// muestra (se crean desde la búsqueda de destino).
class FavoritesSection extends StatelessWidget {
  const FavoritesSection({
    super.key,
    required this.favorites,
    required this.isLoading,
    required this.onFavoriteTap,
    required this.onRemove,
    this.isTablet = false,
  });

  final List<FavoritePlace> favorites;
  final bool isLoading;
  final ValueChanged<FavoritePlace> onFavoriteTap;
  final ValueChanged<FavoritePlace> onRemove;
  final bool isTablet;

  @override
  Widget build(BuildContext context) {
    if (favorites.isEmpty) return const SizedBox.shrink();
    return Padding(
      // Mismo espacio que el resto de secciones del inicio.
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ubicaciones favoritas',
            style: TextStyle(
              color: context.palette.textSecondary,
              fontSize: isTablet ? 13 : 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 8.h),
          if (isLoading) ...[
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColores.primary,
            ),
            SizedBox(height: 8.h),
          ],
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in favorites)
                  _Chip(
                    label: f.name.isNotEmpty ? f.name : f.address,
                    icon: f.name.trim().toLowerCase() == 'casa'
                        ? Icons.home_rounded
                        : Icons.star_rounded,
                    // Sin coordenadas: visible y borrable, pero atenuado.
                    dimmed: f.position == null,
                    onTap: () => onFavoriteTap(f),
                    onRemove: () => onRemove(f),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.icon,
    required this.onTap,
    this.onRemove,
    this.dimmed = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onRemove;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(right: 8.w),
      child: Opacity(
        opacity: dimmed ? 0.5 : 1,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.only(
              left: 10.w,
              right: onRemove == null ? 12.w : 0,
              top: 8.h,
              bottom: 8.h,
            ),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(color: palette.borderSubtle),
              boxShadow: [
                BoxShadow(
                  color: AppColores.ink900.withValues(alpha: 0.05),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: AppColores.primary),
                SizedBox(width: 6.w),
                Text(
                  label,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (onRemove != null)
                  GestureDetector(
                    onTap: onRemove,
                    behavior: HitTestBehavior.opaque,
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8.w,
                        vertical: 2.h,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 14,
                        semanticLabel: 'Eliminar $label',
                        color: palette.textSecondary,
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
