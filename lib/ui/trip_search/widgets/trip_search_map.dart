import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/widgets/MapaGoogle.dart';

import 'driver_glides.dart';

/// Mapa en vivo de la búsqueda: recogida, destino, la ruta y los conductores
/// de alrededor, moviéndose. La cámara mira
/// de la recogida hacia el destino, como en el detalle de la solicitud.
class TripSearchMap extends StatefulWidget {
  const TripSearchMap({
    super.key,
    required this.pickup,
    required this.destination,
    required this.route,
    required this.drivers,
    required this.routeLoading,
  });

  final Coordinates? pickup;
  final Coordinates? destination;
  final List<Coordinates> route;
  final List<ConnectedDriver> drivers;

  /// Ruta trazándose: la cámara espera a tenerla para girar una sola vez.
  final bool routeLoading;

  @override
  State<TripSearchMap> createState() => _TripSearchMapState();
}

class _TripSearchMapState extends State<TripSearchMap> {
  static const double _singlePointZoom = 15;

  /// Perspectiva igual que el detalle de la solicitud: inclinado y girado de
  /// la recogida hacia el destino, en un solo movimiento suave.
  static const double _tilt = 45;

  /// Inclinado (3D) o plano (2D); se alterna con el botón del mapa. En los
  /// dos la ruta queda orientada de la recogida hacia el destino.
  bool _tilted = true;
  static const Duration _turn = Duration(milliseconds: 1100);

  /// Los más cercanos entran en el encuadre: con un viaje corto, encuadrar
  /// solo recogida y destino dejaba fuera a los conductores a 1–4 km.
  static const int _framedDrivers = 3;

  /// En una zona densa el valor de ver más conductores se satura antes.
  static const int _maxDrivers = 50;

  /// 10 cuadros por segundo: de sobra a la velocidad de un carro en el mapa, y
  /// cada cuadro cruza al mapa nativo.
  static const Duration _frame = Duration(milliseconds: 100);

  final _glides = DriverGlides();
  Timer? _glideTimer;
  Duration _elapsed = Duration.zero;

  GoogleMapController? _controller;
  BitmapDescriptor? _pickupIcon;
  BitmapDescriptor? _destinationIcon;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;

  /// Arrastrar el mapa suelta el encuadre automático (si no, la cámara le
  /// peleaba el gesto); "Centrar mapa" lo retoma.
  bool _following = true;
  Offset? _touchStart;

  /// El primer encuadre puede llegar antes que los conductores: cuando
  /// aparecen se re-encuadra UNA vez para incluirlos.
  bool _framedWithDrivers = false;
  int _fitGen = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _glideDrivers();
    if (_pickupIcon == null) _loadIcons(View.of(context).devicePixelRatio);
  }

  /// Re-encuadra cuando llega algo que cambia la vista: recogida, destino,
  /// la ruta terminada (antes llegaba después del encuadre y quedaba fuera)
  /// o los primeros conductores. Mientras la ruta se traza no se mueve:
  /// girar ahora y otra vez al llegar se veía como dos saltos.
  @override
  void didUpdateWidget(covariant TripSearchMap old) {
    super.didUpdateWidget(old);
    _glideDrivers();
    if (!_following || widget.routeLoading) return;
    final changed =
        (old.pickup == null && widget.pickup != null) ||
        (old.destination == null && widget.destination != null) ||
        old.routeLoading ||
        old.route.length != widget.route.length ||
        (!_framedWithDrivers && _nearby.isNotEmpty);
    if (changed) _fit();
  }

  /// El reloj solo corre mientras alguno se esté moviendo.
  void _glideDrivers() {
    _glides.update(
      _nearby,
      now: _elapsed,
      animate: !MediaQuery.disableAnimationsOf(context),
    );
    if (!_glides.isMoving(_elapsed)) return;
    _glideTimer ??= Timer.periodic(_frame, (timer) {
      setState(() => _elapsed += _frame);
      if (_glides.isMoving(_elapsed)) return;
      timer.cancel();
      _glideTimer = null;
    });
  }

  Marker _driverMarker(ConnectedDriver driver) {
    final (:position, :heading) = _glides.of(driver, _elapsed);
    return Marker(
      markerId: MarkerId('conductor_${driver.id}'),
      position: _latLng(position),
      anchor: const Offset(0.5, 0.5),
      // Pegado al mapa: el rumbo vale aunque la cámara gire.
      flat: true,
      rotation: heading,
      // Debajo del pasajero y del destino: son contexto.
      zIndexInt: 0,
      icon:
          (driver.isMoto ? _motoIcon : _carIcon) ??
          BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
    );
  }

  bool _loadingIcons = false;

  Future<void> _loadIcons(double dpr) async {
    if (_loadingIcons) return;
    _loadingIcons = true;
    Future<BitmapDescriptor?> asset(String name, Size size) =>
        MarkerIconHelper.fromAsset(
          'assets/img/$name.png',
          size: size,
          devicePixelRatio: dpr,
        );
    final r = await Future.wait([
      asset('pin_user', const Size(30, 40)),
      asset('pin_meta', const Size(30, 40)),
      asset('icon_mapa', const Size(36, 36)),
      asset('icon_mapa_moto', const Size(36, 36)),
    ]);
    if (!mounted) return;
    setState(() {
      _pickupIcon = r[0];
      _destinationIcon = r[1];
      _carIcon = r[2];
      _motoIcon = r[3];
    });
  }

  /// Activos y a la vista del cliente, del más cercano al más lejano.
  List<ConnectedDriver> get _nearby {
    final pickup = widget.pickup;
    if (pickup == null) return const [];
    final list =
        [
          for (final d in widget.drivers)
            if (pickup.distanceTo(d.position) <= ConnectedDriver.visibleMeters)
              d,
        ]..sort(
          (a, b) => pickup
              .distanceTo(a.position)
              .compareTo(pickup.distanceTo(b.position)),
        );
    return list.take(_maxDrivers).toList();
  }

  void _toggleTilt() {
    setState(() => _tilted = !_tilted);
    _recenter();
  }

  void _recenter() {
    _following = true;
    _fit();
  }

  /// El mapa puede no tener aún su tamaño final justo tras crearse: un
  /// reintento tras un instante alcanza. [_fitGen] descarta los viejos.
  Future<void> _fit() async {
    final gen = ++_fitGen;
    if (await _tryFit(gen)) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (gen == _fitGen) await _tryFit(gen);
  }

  Future<bool> _tryFit(int gen) async {
    final controller = _controller;
    final pickup = widget.pickup;
    final box = context.findRenderObject() as RenderBox?;
    if (controller == null || !mounted || pickup == null) return false;
    if (box == null || !box.hasSize) return false;
    final destination = widget.destination;
    // Antes de animar: el contador redibuja cada segundo y, si se marcara
    // al terminar, el giro de 1,1 s se reiniciaba a mitad de camino.
    _framedWithDrivers = _nearby.isNotEmpty;

    final CameraPosition camera;
    if (destination == null) {
      camera = CameraPosition(target: _latLng(pickup), zoom: _singlePointZoom);
    } else {
      // Ruta completa (no solo sus extremos) y los conductores más cercanos.
      final points = [
        _latLng(pickup),
        _latLng(destination),
        ...widget.route.map(_latLng),
        for (final d in _nearby.take(_framedDrivers)) _latLng(d.position),
      ];
      final bearing = ProyeccionMercator.bearingDegrees(
        _latLng(pickup),
        _latLng(destination),
      );
      final center = _center(points);
      camera = CameraPosition(
        target: center,
        bearing: bearing,
        tilt: _tilted ? _tilt : 0,
        // Margen vertical mayor: con la inclinación, abajo se ve más grande.
        zoom: ProyeccionMercator.boundsZoomRotado(
          points,
          center: center,
          rotacionRad: ProyeccionMercator.rotacionParaRumboArriba(bearing),
          widthPx: box.size.width,
          heightPx: box.size.height,
          margenHorizontal: 70,
          // Inclinado, lo de abajo se ve más grande: necesita más margen.
          margenVertical: _tilted ? 130 : 90,
          zoomMax: 17.5,
        ),
      );
    }
    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(camera),
        duration: _turn,
      );
    } catch (_) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final pickup = widget.pickup;
    final destination = widget.destination;
    final palette = context.palette;

    return Listener(
      onPointerDown: (e) => _touchStart = e.position,
      onPointerMove: (e) {
        final start = _touchStart;
        if (start != null && (e.position - start).distance > 12) {
          _following = false;
        }
      },
      onPointerUp: (_) => _touchStart = null,
      child: Container(
        decoration: BoxDecoration(
          color: palette.cardBackground,
          border: Border.all(color: palette.borderSubtle),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Colors.black12,
              blurRadius: 8,
              offset: Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        // El mapa se recorta por DENTRO del borde (radio menos su grosor): con
        // solo el recorte exterior, sus esquinas tapaban la curva del borde.
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16 - 1),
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
                        for (final d in _nearby) _driverMarker(d),
                        Marker(
                          markerId: const MarkerId('cliente'),
                          position: _latLng(pickup),
                          anchor: const Offset(0.5, 1),
                          zIndexInt: 2,
                          icon: _pickupIcon ?? BitmapDescriptor.defaultMarker,
                        ),
                        if (destination != null)
                          Marker(
                            markerId: const MarkerId('destino'),
                            position: _latLng(destination),
                            anchor: const Offset(0.5, 1),
                            zIndexInt: 1,
                            icon:
                                _destinationIcon ??
                                BitmapDescriptor.defaultMarker,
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
                        // Con la ruta trazándose espera a que llegue (didUpdateWidget).
                        if (!widget.routeLoading) {
                          WidgetsBinding.instance.addPostFrameCallback(
                            (_) => _fit(),
                          );
                        }
                      },
                    ),
                    Positioned(
                      bottom: 12,
                      right: 12,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MapButton(
                            tooltip: _tilted ? 'Ver plano' : 'Ver inclinado',
                            onPressed: _toggleTilt,
                            // Relleno: inclinado; contorno: plano.
                            child: Icon(
                              _tilted ? Icons.map_rounded : Icons.map_outlined,
                              color: palette.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _MapButton(
                            tooltip: 'Centrar mapa',
                            onPressed: _recenter,
                            child: Icon(
                              Icons.center_focus_strong,
                              color: palette.textPrimary,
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

  @override
  void dispose() {
    _glideTimer?.cancel();
    _controller = null;
    super.dispose();
  }
}

LatLng _latLng(Coordinates c) => LatLng(c.latitude, c.longitude);

LatLng _center(List<LatLng> points) {
  var south = points.first.latitude, north = south;
  var west = points.first.longitude, east = west;
  for (final p in points) {
    south = math.min(south, p.latitude);
    north = math.max(north, p.latitude);
    west = math.min(west, p.longitude);
    east = math.max(east, p.longitude);
  }
  return LatLng((south + north) / 2, (west + east) / 2);
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.onPressed,
    required this.child,
  });

  final String tooltip;
  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.surface,
      shape: const CircleBorder(),
      elevation: 3,
      child: IconButton(tooltip: tooltip, onPressed: onPressed, icon: child),
    );
  }
}
