import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Nombre, calificación y foto del conductor.
class DriverProfileCard extends StatelessWidget {
  const DriverProfileCard({
    super.key,
    required this.name,
    required this.photoUrl,
    required this.rating,
    required this.ratingCount,
  });

  final String name;
  final String? photoUrl;
  final double rating;
  final int ratingCount;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 110),
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: palette.cardBackground,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: palette.borderSubtle, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: palette.borderSubtle,
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.toUpperCase(),
                  style: TextStyle(
                    fontSize: 20.sp,
                    fontWeight: FontWeight.w900,
                    color: palette.textPrimary,
                  ),
                ),
                SizedBox(height: 10.h),
                // Encoge en vez de desbordar con la letra del sistema grande.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: _Stars(rating: rating.clamp(0.0, 5.0)),
                ),
                SizedBox(height: 6.h),
                Text(
                  ratingCount > 0
                      ? 'Basado en $ratingCount calificaciones de clientes'
                      : 'Aún sin calificaciones de clientes',
                  style: TextStyle(
                    color: palette.textSecondary,
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 12.w),
          _Avatar(name: name, url: photoUrl ?? ''),
        ],
      ),
    );
  }
}

class _Stars extends StatelessWidget {
  const _Stars({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 5; i++)
        Padding(
          padding: EdgeInsets.only(right: 4.w),
          child: Icon(
            rating >= i + 1
                ? Icons.star
                : rating >= i + 0.5
                ? Icons.star_half
                : Icons.star_border,
            color: rating >= i + 0.5 ? AppColores.primary : AppColores.grey400,
            size: 18,
          ),
        ),
      SizedBox(width: 6.w),
      Text(
        rating.toStringAsFixed(1),
        style: TextStyle(
          color: context.palette.textPrimary,
          fontSize: 16.sp,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        '/5.0',
        style: TextStyle(
          color: context.palette.textSecondary,
          fontSize: 13.sp,
          fontWeight: FontWeight.w600,
        ),
      ),
    ],
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url});

  final String name;
  final String url;

  Widget _circle(BuildContext context, Widget child) => Container(
    width: 100.w,
    height: 100.h,
    decoration: BoxDecoration(
      color: context.palette.grey200,
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final initial = _circle(
      context,
      Text(
        name.isEmpty ? 'C' : name[0].toUpperCase(),
        style: TextStyle(
          fontSize: 40.sp,
          fontWeight: FontWeight.bold,
          color: context.palette.textPrimary,
        ),
      ),
    );
    if (url.isEmpty) return initial;
    return ClipOval(
      child: CachedNetworkImage(
        imageUrl: url,
        width: 100.w,
        height: 100.h,
        fit: BoxFit.cover,
        // ~100×100 visual a densidad 2x.
        memCacheWidth: 200,
        memCacheHeight: 200,
        placeholder: (context, _) => _circle(
          context,
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColores.primary,
            ),
          ),
        ),
        errorWidget: (_, _, _) => initial,
      ),
    );
  }
}
