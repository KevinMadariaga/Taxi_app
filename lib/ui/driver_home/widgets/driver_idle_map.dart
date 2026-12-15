import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/services/app_remote_config_service.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Mapa mientras no hay una solicitud abierta: una imagen estática centrada
/// en el conductor. Solo dice "estás aquí", y un mapa en vivo gasta GPU y
/// memoria para eso.
class DriverIdleMap extends StatelessWidget {
  const DriverIdleMap({super.key, required this.position});

  final Coordinates? position;

  /// Cuatro decimales (~11 m): el GPS oscila unos metros aun quieto y cada
  /// variación pedía (y facturaba) una imagen nueva.
  static String _center(Coordinates p) =>
      '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  static String _url(
    String center,
    int width,
    int height,
    String apiKey, {
    required bool isDark,
  }) => Uri.https('maps.googleapis.com', '/maps/api/staticmap', {
    'center': center,
    'zoom': '16',
    'size': '${width}x$height',
    'scale': '2',
    'maptype': 'roadmap',
    'key': apiKey,
    if (isDark) 'style': MapStyle.staticMapsQueryParams,
  }).toString();

  @override
  Widget build(BuildContext context) {
    final position = this.position;
    if (position == null) return const _Loading();
    final center = _center(position);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // Static Maps acepta como máximo 640×640.
            final width = constraints.maxWidth.clamp(100.0, 640.0).round();
            final height = constraints.maxHeight.clamp(100.0, 640.0).round();
            return FutureBuilder<String>(
              // El service la guarda: reconstruir no vuelve a pedirla.
              future: AppRemoteConfigService.instance.fetchStaticMapsApiKey(),
              builder: (context, key) {
                if (key.connectionState != ConnectionState.done) {
                  return const _Loading();
                }
                final apiKey = key.data ?? '';
                if (apiKey.isEmpty) return const _Unavailable();
                return CachedNetworkImage(
                  key: ValueKey('$center,$width,$height,$isDark'),
                  imageUrl: _url(center, width, height, apiKey, isDark: isDark),
                  fit: BoxFit.cover,
                  placeholder: (_, _) => const _Loading(),
                  errorWidget: (_, _, error) {
                    ErrorReporter.report(
                      error,
                      StackTrace.current,
                      reason: 'driver_home: imagen de Static Maps',
                    );
                    return const _Unavailable();
                  },
                );
              },
            );
          },
        ),
        // La mitad de su alto hacia arriba: la punta del pin, y no su centro,
        // queda sobre la ubicación.
        Center(
          child: Transform.translate(
            offset: const Offset(0, -18),
            child: const Icon(
              Icons.location_on,
              size: 36,
              color: AppColores.primary,
              shadows: [Shadow(color: Colors.black45, blurRadius: 6)],
            ),
          ),
        ),
      ],
    );
  }
}

class _Unavailable extends StatelessWidget {
  const _Unavailable();

  @override
  Widget build(BuildContext context) => Container(
    color: context.palette.grey300.withValues(alpha: 0.35),
    alignment: Alignment.center,
    child: Icon(
      Icons.map_outlined,
      size: 40,
      color: context.palette.textSecondary.withValues(alpha: 0.6),
    ),
  );
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => Container(
    color: context.palette.grey300.withValues(alpha: 0.35),
    alignment: Alignment.center,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
        SizedBox(height: 10.h),
        Text(
          'Cargando ubicación...',
          style: TextStyle(
            fontSize: 12.5.sp,
            fontWeight: FontWeight.w600,
            color: context.palette.textSecondary,
          ),
        ),
      ],
    ),
  );
}
