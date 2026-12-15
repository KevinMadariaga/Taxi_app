import 'dart:math' as math;
import 'dart:ui';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';

/// Cámara que muestra [points] con el avance de [from] a [to] hacia arriba.
CameraPosition legCamera(
  List<LatLng> points, {
  required LatLng from,
  required LatLng to,
  required Size size,
  double tilt = 0,

  /// Para cuando ya casi llegó: tan cerca, el rumbo entre los dos es ruido.
  double? bearing,
}) {
  if (from == to) {
    return CameraPosition(
      target: to,
      zoom: 16,
      tilt: tilt,
      bearing: bearing ?? 0,
    );
  }
  final lats = points.map((p) => p.latitude);
  final lngs = points.map((p) => p.longitude);
  final center = LatLng(
    (lats.reduce(math.min) + lats.reduce(math.max)) / 2,
    (lngs.reduce(math.min) + lngs.reduce(math.max)) / 2,
  );
  final heading = bearing ?? ProyeccionMercator.bearingDegrees(from, to);
  return CameraPosition(
    target: center,
    bearing: heading,
    tilt: tilt,
    zoom: ProyeccionMercator.boundsZoomRotado(
      points,
      center: center,
      rotacionRad: ProyeccionMercator.rotacionParaRumboArriba(heading),
      widthPx: size.width,
      heightPx: size.height,
      margenHorizontal: 80,
      // El pin de llegada sobresale 40 px por encima de su punto. Inclinado,
      // lo de abajo se ve más grande: necesita más margen.
      margenVertical: tilt > 0 ? 130 : 100,
      zoomMax: 17.5,
    ),
  );
}
