import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/services/app_remote_config_service.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';

/// Mapa mientras no hay una solicitud abierta: una imagen estática centrada
/// en el conductor, con el valor de cada solicitud sobre su recogida. Un mapa
/// en vivo gastaría GPU y memoria para eso.
class DriverIdleMap extends StatelessWidget {
  const DriverIdleMap({
    super.key,
    required this.position,
    this.isConnected = false,
    this.isMoto = false,
    this.requests = const [],
    this.isNew,
  });

  final Coordinates? position;
  final bool isConnected;
  final bool isMoto;
  final List<OpenTripRequest> requests;
  final bool Function(OpenTripRequest request)? isNew;

  /// Static Maps acepta como máximo 640×640.
  static const _maxImageSide = 640.0;

  /// Cuatro decimales (~11 m): el GPS oscila unos metros aun quieto y cada
  /// variación pedía (y facturaba) una imagen nueva.
  static String _center(Coordinates p) =>
      '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  static String _url(
    String center,
    Size size,
    int zoom,
    String apiKey, {
    required bool isDark,
  }) => Uri.https('maps.googleapis.com', '/maps/api/staticmap', {
    'center': center,
    'zoom': '$zoom',
    'size': '${size.width.round()}x${size.height.round()}',
    'scale': '2',
    'maptype': 'roadmap',
    'key': apiKey,
    if (isDark) 'style': MapStyle.staticMapsQueryParams,
  }).toString();

  static LatLng _latLng(Coordinates p) => LatLng(p.latitude, p.longitude);

  /// El más cercano que muestra todas las solicitudes. Entero: cada nivel es
  /// una imagen distinta.
  static int zoomFor(
    Coordinates center,
    List<OpenTripRequest> requests,
    Size s,
  ) {
    if (requests.isEmpty) return 16;
    return ProyeccionMercator.boundsZoomRotado(
      [for (final r in requests) _latLng(r.pickup)],
      center: _latLng(center),
      rotacionRad: 0,
      widthPx: s.width,
      // Con el listado abierto queda libre cerca de un tercio.
      heightPx: s.height * 0.35,
      zoomMin: 12,
      zoomMax: 16,
      margenVertical: 90,
    ).floor();
  }

  @override
  Widget build(BuildContext context) {
    final position = this.position;
    if (position == null) return const _Loading();
    final center = _center(position);
    // Ya hay ubicación: mientras baja la imagen basta el fondo.
    final blank = ColoredBox(color: context.palette.grey200);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = constraints.biggest;
        // Más grande que el máximo: se pide con la misma proporción y se
        // amplía, para que los valores caigan sobre su sitio.
        final scale = math.max(1.0, box.longestSide / _maxImageSide);
        final image = box / scale;
        final zoom = zoomFor(position, requests, image);
        return Stack(
          fit: StackFit.expand,
          children: [
            FutureBuilder<String>(
              // El service la guarda: reconstruir no vuelve a pedirla.
              future: AppRemoteConfigService.instance.fetchStaticMapsApiKey(),
              builder: (context, key) {
                if (key.connectionState != ConnectionState.done) {
                  return blank;
                }
                final apiKey = key.data ?? '';
                if (apiKey.isEmpty) return const _Unavailable();
                return CachedNetworkImage(
                  imageUrl: _url(center, image, zoom, apiKey, isDark: isDark),
                  fit: BoxFit.fill,
                  // Al cambiar de zoom queda la anterior hasta que llega la
                  // nueva, en vez de volver a la carga.
                  useOldImageOnUrlChange: true,
                  placeholder: (_, _) => blank,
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
            ),
            Center(
              child: Container(
                width: 152,
                height: 152,
                alignment: Alignment.center,
                decoration: isConnected
                    ? BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColores.primary.withValues(alpha: 0.2),
                        border: Border.all(
                          color: AppColores.primary.withValues(alpha: 0.7),
                          width: 2,
                        ),
                      )
                    : null,
                child: Image.asset(
                  isMoto
                      ? 'assets/img/icon_mapa_moto.png'
                      : 'assets/img/icon_mapa.png',
                  height: 42,
                  cacheHeight: 126,
                  semanticLabel: 'Tu ubicación',
                ),
              ),
            ),
            // De la más lejana a la más cercana: si se encima alguna, queda
            // arriba la más próxima.
            for (final r in requests.reversed)
              if (r.fare != null)
                _priceTag(r, position, zoom, scale, box.center(Offset.zero)),
          ],
        );
      },
    );
  }

  Widget _priceTag(
    OpenTripRequest request,
    Coordinates position,
    int zoom,
    double scale,
    Offset middle,
  ) {
    final point =
        middle +
        ProyeccionMercator.pixelOffset(
              center: _latLng(position),
              point: _latLng(request.pickup),
              zoom: zoom.toDouble(),
            ) *
            scale;
    return Positioned(
      key: ValueKey('tag-${request.id}'),
      left: point.dx,
      top: point.dy,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -1),
        child: _PriceTag(
          fare: request.fare!,
          highlighted: isNew?.call(request) ?? false,
        ),
      ),
    );
  }
}

class _PriceTag extends StatelessWidget {
  const _PriceTag({required this.fare, required this.highlighted});

  final double fare;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // El listado de abajo ya lo lee el lector de pantalla.
    return ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: highlighted ? AppColores.primary : palette.surface,
            elevation: 3,
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                '\$${formatCurrency(fare)}',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: highlighted ? AppColores.ink900 : palette.textPrimary,
                ),
              ),
            ),
          ),
          Container(width: 3, height: 7, color: palette.textPrimary),
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: palette.textPrimary,
              shape: BoxShape.circle,
              border: Border.all(color: palette.surface, width: 2),
            ),
          ),
        ],
      ),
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
          'Buscando tu ubicación...',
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
