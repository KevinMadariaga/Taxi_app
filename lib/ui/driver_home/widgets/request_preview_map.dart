import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/core/widgets/map_button_colors.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Del conductor al cliente, o del cliente a su destino.
enum TripLeg { pickup, trip }

/// Recorrido de la solicitud abierta: `GoogleMap` real (no la imagen
/// estática de `MapaPrevisualizacionSolicitud`) — el conductor puede
/// mover/hacer zoom con gestos antes de decidir. El mapa se gira para que cada
/// tramo avance hacia arriba, y dos botones alternan entre ir por el cliente
/// y llevarlo a su destino.
class RequestPreviewMap extends StatefulWidget {
  const RequestPreviewMap({
    super.key,
    required this.driver,
    required this.pickup,
    this.isMoto = false,
    this.pickupRoute = const [],
    this.destination,
    this.tripRoute = const [],
  });

  /// Parte de abajo que tapa la hoja, para que sus esquinas redondeadas
  /// tengan mapa detrás.
  static const sheetOverlap = 24.0;

  final Coordinates? driver;
  final Coordinates pickup;
  final bool isMoto;

  /// Ruta real (OSRM) conductor→cliente, si ya se resolvió.
  final List<Coordinates> pickupRoute;

  /// Destino final del viaje — `null` si la solicitud no lo trae.
  final Coordinates? destination;

  /// Ruta real (OSRM) cliente→destino, si ya se resolvió.
  final List<Coordinates> tripRoute;

  /// Cámara que muestra [points] con el avance de [from] a [to] hacia arriba.
  static CameraPosition cameraFor(
    List<LatLng> points, {
    required LatLng from,
    required LatLng to,
    required Size size,
  }) {
    if (from == to) return CameraPosition(target: to, zoom: 16);
    final lats = points.map((p) => p.latitude);
    final lngs = points.map((p) => p.longitude);
    final center = LatLng(
      (lats.reduce(math.min) + lats.reduce(math.max)) / 2,
      (lngs.reduce(math.min) + lngs.reduce(math.max)) / 2,
    );
    final bearing = ProyeccionMercator.bearingDegrees(from, to);
    return CameraPosition(
      target: center,
      bearing: bearing,
      zoom: ProyeccionMercator.boundsZoomRotado(
        points,
        center: center,
        rotacionRad: ProyeccionMercator.rotacionParaRumboArriba(bearing),
        widthPx: size.width,
        heightPx: size.height,
        margenHorizontal: 80,
        // El pin de llegada sobresale 40 px por encima de su punto.
        margenVertical: 100,
        zoomMax: 17.5,
      ),
    );
  }

  @override
  State<RequestPreviewMap> createState() => _RequestPreviewMapState();
}

class _RequestPreviewMapState extends State<RequestPreviewMap> {
  /// El mismo para los tres: se ven del mismo alto.
  static const _iconSize = Size(42, 42);
  static const _turn = Duration(milliseconds: 900);

  GoogleMapController? _controller;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;
  BitmapDescriptor? _clientIcon;
  BitmapDescriptor? _flagIcon;

  TripLeg _leg = TripLeg.pickup;

  /// Hasta que el conductor mueve el mapa con el dedo: desde ahí la cámara
  /// solo cambia con los botones.
  bool _following = true;
  Offset? _touchStart;

  /// Generación del último encuadre disparado — descarta reintentos viejos
  /// que resolverían después de uno más nuevo (ver `_fitToPoints`).
  int _fitGen = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadIcons();
  }

  @override
  void didUpdateWidget(covariant RequestPreviewMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    // El GPS y las rutas llegan después de abrir. No en cada cambio de
    // posición: la cámara no debe moverse sola todo el tiempo.
    final arrived = switch (_leg) {
      TripLeg.pickup =>
        (oldWidget.driver == null && widget.driver != null) ||
            (oldWidget.pickupRoute.isEmpty && widget.pickupRoute.isNotEmpty),
      TripLeg.trip =>
        oldWidget.tripRoute.isEmpty && widget.tripRoute.isNotEmpty,
    };
    if (_following && arrived) _fit();
  }

  Future<void> _loadIcons() async {
    if (_carIcon != null) return;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    Future<BitmapDescriptor?> asset(String name, Size size) =>
        MarkerIconHelper.fromAsset(
          'assets/img/$name.png',
          size: size,
          devicePixelRatio: dpr,
        );
    final icons = await Future.wait([
      asset('icon_mapa', _iconSize),
      asset('icon_mapa_moto', _iconSize),
      asset('pin_user', _iconSize),
      asset('pin_meta', _iconSize),
    ]);
    if (!mounted) return;
    setState(() {
      _carIcon = icons[0];
      _motoIcon = icons[1];
      _clientIcon = icons[2];
      _flagIcon = icons[3];
    });
  }

  static LatLng _latLng(Coordinates p) => LatLng(p.latitude, p.longitude);

  (LatLng from, LatLng to, List<LatLng> points) get _legPoints {
    final pickup = widget.pickup;
    final (from, to, route) = switch (_leg) {
      TripLeg.pickup => (widget.driver ?? pickup, pickup, widget.pickupRoute),
      TripLeg.trip => (pickup, widget.destination ?? pickup, widget.tripRoute),
    };
    return (
      _latLng(from),
      _latLng(to),
      [from, ...route, to].map(_latLng).toList(),
    );
  }

  void _show(TripLeg leg) {
    setState(() => _leg = leg);
    _following = true;
    _fit();
  }

  /// El mapa puede no tener aún su tamaño final justo tras crearse: un
  /// reintento tras un instante alcanza. [_fitGen] descarta los viejos.
  Future<void> _fit() async {
    final generation = ++_fitGen;
    if (await _tryFit()) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (generation == _fitGen) await _tryFit();
  }

  Future<bool> _tryFit() async {
    final controller = _controller;
    if (controller == null || !mounted) return false;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final (from, to, points) = _legPoints;
    final camera = RequestPreviewMap.cameraFor(
      points,
      from: from,
      to: to,
      size: _mapPadding(context).deflateSize(box.size),
    );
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

  /// Lo que tapan la barra de estado, los botones y la hoja. El logo de
  /// Google queda por encima de los botones.
  static EdgeInsets _mapPadding(BuildContext context) => EdgeInsets.only(
    top: MediaQuery.paddingOf(context).top,
    bottom: RequestPreviewMap.sheetOverlap + _LegButton.height + 12,
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pickup = _latLng(widget.pickup);
    final driver = widget.driver == null ? null : _latLng(widget.driver!);
    final destination = widget.destination == null
        ? null
        : _latLng(widget.destination!);

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('cliente'),
        position: pickup,
        anchor: const Offset(0.5, 1),
        zIndexInt: 2,
        icon:
            _clientIcon ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
      if (driver != null)
        Marker(
          markerId: const MarkerId('conductor'),
          position: driver,
          anchor: const Offset(0.5, 0.5),
          flat: true,
          rotation: ProyeccionMercator.bearingDegrees(driver, pickup),
          icon:
              (widget.isMoto ? _motoIcon : _carIcon) ??
              BitmapDescriptor.defaultMarkerWithHue(
                widget.isMoto
                    ? BitmapDescriptor.hueGreen
                    : BitmapDescriptor.hueAzure,
              ),
        ),
      if (destination != null)
        Marker(
          markerId: const MarkerId('destino'),
          position: destination,
          anchor: const Offset(0.5, 1),
          zIndexInt: 1,
          icon:
              _flagIcon ??
              BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
        ),
    };

    final polylines = <Polyline>{
      if (widget.pickupRoute.length >= 2)
        Polyline(
          polylineId: const PolylineId('recogida'),
          points: widget.pickupRoute.map(_latLng).toList(),
          // Ir por el cliente en neutro; el viaje que se cobra, en marca.
          color: isDark ? Colors.white : AppColores.ink900,
          width: 5,
        ),
      if (widget.tripRoute.length >= 2)
        Polyline(
          polylineId: const PolylineId('viaje'),
          points: widget.tripRoute.map(_latLng).toList(),
          color: AppColores.primary,
          width: 5,
        ),
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: (e) => _touchStart = e.position,
          onPointerMove: (e) {
            final start = _touchStart;
            if (start != null && (e.position - start).distance > 12) {
              _following = false;
            }
          },
          child: GoogleMap(
            // Ya girado: al abrir solo se acerca, sin dar la vuelta.
            initialCameraPosition: CameraPosition(
              target: driver ?? pickup,
              zoom: 15,
              bearing: driver == null
                  ? 0
                  : ProyeccionMercator.bearingDegrees(driver, pickup),
            ),
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            compassEnabled: false,
            style: isDark ? MapStyle.googleMapJson : null,
            // El encuadre y el logo de Google quedan por encima de la hoja.
            padding: _mapPadding(context),
            markers: markers,
            polylines: polylines,
            onMapCreated: (controller) {
              _controller = controller;
              // Post-frame: `onMapCreated` dispara antes de que el mapa tenga
              // su tamaño final, y `newLatLngBounds` falla sin layout.
              WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
            },
          ),
        ),
        Positioned(
          bottom: RequestPreviewMap.sheetOverlap + 8,
          left: 12,
          right: 12,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _LegButton(
                icon: Icons.person_pin_circle_rounded,
                label: 'Recoger',
                tooltip: 'Ver el camino hasta el cliente',
                selected: _leg == TripLeg.pickup,
                onPressed: () => _show(TripLeg.pickup),
              ),
              if (destination != null)
                _LegButton(
                  icon: Icons.flag_rounded,
                  label: 'Llevar',
                  tooltip: 'Ver el camino del cliente al destino',
                  selected: _leg == TripLeg.trip,
                  onPressed: () => _show(TripLeg.trip),
                ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _controller = null;
    super.dispose();
  }
}

class _LegButton extends StatelessWidget {
  const _LegButton({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.selected,
    required this.onPressed,
  });

  static const height = 40.0;

  final IconData icon;
  final String label;
  final String tooltip;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = mapButtonColors(context);
    final controls = controlColors(context);
    final color = selected ? Colors.white : colors.foreground;
    return Semantics(
      selected: selected,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: selected ? controls.primary : colors.background,
          elevation: 3,
          shadowColor: Colors.black45,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: selected
                ? BorderSide(color: controls.primaryBorder, width: 2)
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            // Medida fija: los dos iguales aunque un texto sea más largo.
            child: SizedBox(
              width: 92,
              height: height,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        icon,
                        size: 16,
                        color: selected ? AppColores.primary : color,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
