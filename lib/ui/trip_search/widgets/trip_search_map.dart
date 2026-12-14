import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/disponibilidad_conductores.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/widgets/MapaGoogle.dart';

/// Mapa en vivo de la búsqueda: recogida, destino, la ruta y los conductores
/// del radio del reparto (a los que les llega la solicitud). La cámara se
/// encuadra sola y después no se mueve, para no pelearle los gestos.
class TripSearchMap extends StatefulWidget {
  const TripSearchMap({
    super.key,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.drivers,
  });

  final Coordinates? pickup;
  final Coordinates? destination;
  final List<Coordinates> route;
  final List<ConnectedDriver> drivers;

  @override
  State<TripSearchMap> createState() => _TripSearchMapState();
}

class _TripSearchMapState extends State<TripSearchMap> {
  static const double _padding = 64;
  static const double _singlePointZoom = 15;

  /// Los más cercanos entran en el encuadre: con un viaje corto, encuadrar
  /// solo recogida y destino dejaba fuera a los conductores a 1–3 km.
  static const int _framedDrivers = 3;

  /// En una zona densa el valor de ver más conductores se satura antes.
  static const int _maxDrivers = 20;

  GoogleMapController? _controller;
  BitmapDescriptor? _pickupIcon;
  BitmapDescriptor? _destinationIcon;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;

  /// El primer encuadre puede llegar antes que los conductores: cuando
  /// aparecen se re-encuadra UNA vez para incluirlos.
  bool _framedWithDrivers = false;
  int _fitGen = 0;

  @override
  void initState() {
    super.initState();
    _loadIcons();
  }

  @override
  void didUpdateWidget(covariant TripSearchMap old) {
    super.didUpdateWidget(old);
    final newPoint =
        (old.destination == null && widget.destination != null) ||
        (old.pickup == null && widget.pickup != null);
    if (newPoint || (!_framedWithDrivers && _nearby.isNotEmpty)) _fit();
  }

  Future<void> _loadIcons() async {
    final r = await Future.wait([
      MarkerIconHelper.fromIcon(
        Icons.person,
        44,
        AppColores.ink900,
        borderColor: Colors.white,
        backgroundColor: AppColores.primary,
      ),
      MarkerIconHelper.fromIcon(
        Icons.flag,
        44,
        AppColores.primaryDark,
        borderColor: Colors.white,
        backgroundColor: AppColores.brand200,
      ),
      MarkerIconHelper.fromAsset(
        'assets/img/icon_mapa.png',
        size: const Size(36, 36),
      ),
      MarkerIconHelper.fromAsset(
        'assets/img/icon_mapa_moto.png',
        size: const Size(36, 36),
      ),
    ]);
    if (!mounted) return;
    setState(() {
      _pickupIcon = r[0];
      _destinationIcon = r[1];
      _carIcon = r[2];
      _motoIcon = r[3];
    });
  }

  /// Activos y dentro del radio del reparto, del más cercano al más lejano.
  List<ConnectedDriver> get _nearby {
    final pickup = widget.pickup;
    if (pickup == null) return const [];
    final list =
        [
          for (final d in widget.drivers)
            if (pickup.distanceTo(d.position) <= radioBusquedaMetros) d,
        ]..sort(
          (a, b) => pickup
              .distanceTo(a.position)
              .compareTo(pickup.distanceTo(b.position)),
        );
    return list.take(_maxDrivers).toList();
  }

  /// `newLatLngBounds` falla si el mapa aún no tiene su tamaño final: un
  /// reintento tras un instante alcanza. [_fitGen] descarta los viejos.
  Future<void> _fit() async {
    final gen = ++_fitGen;
    if (await _tryFit(gen)) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (gen == _fitGen) await _tryFit(gen);
  }

  Future<bool> _tryFit(int gen) async {
    final controller = _controller;
    final points = [
      ?widget.pickup,
      ?widget.destination,
      for (final d in _nearby.take(_framedDrivers)) d.position,
    ];
    if (controller == null || !mounted || points.isEmpty) return false;
    final withDrivers = _nearby.isNotEmpty;
    final update = points.length < 2
        ? CameraUpdate.newLatLngZoom(_latLng(points.first), _singlePointZoom)
        : CameraUpdate.newLatLngBounds(_bounds(points), _padding);
    try {
      await controller.animateCamera(update);
    } catch (_) {
      return false;
    }
    if (gen == _fitGen) _framedWithDrivers = withDrivers;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup;
    final destination = widget.destination;
    final palette = context.palette;

    return Container(
      decoration: BoxDecoration(
        color: palette.cardBackground,
        border: Border.all(color: palette.textPrimary, width: 1.5),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: pickup == null
          ? Center(
              child: SizedBox.square(
                dimension: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: palette.textSecondary,
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                Mapagoogle(
                  initialTarget: _latLng(pickup),
                  initialZoom: _singlePointZoom,
                  myLocationEnabled: false,
                  myLocationButtonEnabled: false,
                  markers: {
                    for (final (i, d) in _nearby.indexed)
                      Marker(
                        markerId: MarkerId('conductor_$i'),
                        position: _latLng(d.position),
                        anchor: const Offset(0.5, 0.5),
                        // Debajo del pasajero y del destino: son contexto.
                        zIndexInt: 0,
                        icon:
                            (d.isMoto ? _motoIcon : _carIcon) ??
                            BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueAzure,
                            ),
                      ),
                    Marker(
                      markerId: const MarkerId('cliente'),
                      position: _latLng(pickup),
                      anchor: const Offset(0.5, 0.5),
                      zIndexInt: 2,
                      icon: _pickupIcon ?? BitmapDescriptor.defaultMarker,
                    ),
                    if (destination != null)
                      Marker(
                        markerId: const MarkerId('destino'),
                        position: _latLng(destination),
                        anchor: const Offset(0.5, 0.5),
                        zIndexInt: 1,
                        icon:
                            _destinationIcon ?? BitmapDescriptor.defaultMarker,
                      ),
                  },
                  // La ruta "engancha" al punto ruteable más cercano: se
                  // agregan las coordenadas exactas para que toque los íconos.
                  polylines: {
                    if (destination != null && widget.route.length >= 2)
                      Polyline(
                        polylineId: const PolylineId('ruta'),
                        points: [
                          _latLng(pickup),
                          ...widget.route.map(_latLng),
                          _latLng(destination),
                        ],
                        color: AppColores.primary,
                        width: 5,
                      ),
                  },
                  onMapCreated: (controller) {
                    _controller = controller;
                    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
                  },
                ),
                Positioned(
                  bottom: 12,
                  right: 12,
                  child: Material(
                    color: palette.surface,
                    shape: const CircleBorder(),
                    elevation: 3,
                    child: IconButton(
                      tooltip: 'Centrar mapa',
                      color: palette.textPrimary,
                      onPressed: _fit,
                      icon: const Icon(Icons.center_focus_strong),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  @override
  void dispose() {
    _controller = null;
    super.dispose();
  }
}

LatLng _latLng(Coordinates c) => LatLng(c.latitude, c.longitude);

LatLngBounds _bounds(List<Coordinates> points) {
  var south = points.first.latitude, north = south;
  var west = points.first.longitude, east = west;
  for (final p in points) {
    south = math.min(south, p.latitude);
    north = math.max(north, p.latitude);
    west = math.min(west, p.longitude);
    east = math.max(east, p.longitude);
  }
  return LatLngBounds(
    southwest: LatLng(south, west),
    northeast: LatLng(north, east),
  );
}
