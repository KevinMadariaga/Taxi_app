import 'dart:math' as math;
import 'dart:ui';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';

const _maxZoom = 17.5;

/// Cámara que muestra [points] con el avance de [from] a [to] hacia arriba.
CameraPosition legCamera(
  List<LatLng> points, {
  required LatLng from,
  required LatLng to,
  required Size size,

  /// Para cuando ya casi llegó: tan cerca, el rumbo entre los dos es ruido.
  double? bearing,

  /// [to] queda fijo en el centro, en vez de centrar todo el recorrido.
  bool centerTarget = false,
}) {
  if (from == to) {
    return CameraPosition(
      target: to,
      // Con el destino fijo, llegar justo a él no debe alejar el mapa.
      zoom: centerTarget && bearing != null ? _maxZoom : 16,
      bearing: bearing ?? 0,
    );
  }
  final lats = points.map((p) => p.latitude);
  final lngs = points.map((p) => p.longitude);
  final center = centerTarget
      ? to
      : LatLng(
          (lats.reduce(math.min) + lats.reduce(math.max)) / 2,
          (lngs.reduce(math.min) + lngs.reduce(math.max)) / 2,
        );
  final heading = bearing ?? ProyeccionMercator.bearingDegrees(from, to);
  return CameraPosition(
    target: center,
    bearing: heading,
    zoom: ProyeccionMercator.boundsZoomRotado(
      points,
      center: center,
      rotacionRad: ProyeccionMercator.rotacionParaRumboArriba(heading),
      widthPx: size.width,
      heightPx: size.height,
      margenHorizontal: 80,
      // El pin de llegada sobresale 40 px por encima de su punto.
      margenVertical: 100,
      zoomMax: _maxZoom,
    ),
  );
}
