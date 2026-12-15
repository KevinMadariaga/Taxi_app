import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/services/map_service_adapter.dart' as adapter;
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Recorrido de la solicitud abierta: `GoogleMap` real (no la imagen
/// estática de `MapaPrevisualizacionSolicitud`) — el conductor puede
/// mover/hacer zoom con gestos antes de decidir, con un botón para volver a
/// encuadrar todo (`_fitToPoints`).
///
/// Deliberadamente NO se reutiliza para `ViajeConductorScreen` (viaje ya en
/// curso): ese mapa estático se eligió a propósito para no mantener un
/// `GoogleMapController` en vivo corriendo de fondo del viaje — ver comentario
/// en `viaje_conductor_screen.dart`. Acá sí vale el costo porque, mientras la
/// preview está abierta, el inicio YA desmonta su mapa en espera
/// (`DriverIdleMap`) — no hay dos mapas en vivo compitiendo.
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

  @override
  State<RequestPreviewMap> createState() => _RequestPreviewMapState();
}

class _RequestPreviewMapState extends State<RequestPreviewMap> {
  static const adapter.MapService _mapService = adapter.MapService();

  // Padding más chico que el default (80): esta tarjeta es más angosta que
  // un mapa a pantalla completa, mismo criterio que ya usaba el mapa
  // estático (`_margenHorizontal`/`_margenVertical` en
  // `MapaPrevisualizacionSolicitud`).
  static const double _cameraPadding = 72;
  static const double _singlePointZoom = 16;

  GoogleMapController? _controller;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;
  BitmapDescriptor? _clientIcon;
  BitmapDescriptor? _flagIcon;

  // El primer encuadre puede llegar sin `driver` (GPS todavía sin
  // fix) — cuando el conductor aparece después se re-encuadra UNA vez para
  // incluirlo. Fuera de ese caso no se vuelve a mover la cámara sola: el
  // mapa es interactivo a propósito, un auto-refit periódico pisaría
  // cualquier gesto del conductor.
  bool _fitIncludedDriver = false;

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
    if (!_fitIncludedDriver &&
        widget.driver != null &&
        oldWidget.driver == null) {
      _fitToPoints();
    }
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
      asset('icon_mapa', const Size(28, 28)),
      asset('icon_mapa_moto', const Size(28, 28)),
      asset('pin_user', const Size(30, 40)),
      asset('pin_meta', const Size(30, 40)),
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

  List<LatLng> get _points => [
    for (final p in [
      ?widget.driver,
      ...widget.pickupRoute,
      widget.pickup,
      ...widget.tripRoute,
      ?widget.destination,
    ])
      _latLng(p),
  ];

  Future<void> _fitToPoints() async {
    final generation = ++_fitGen;

    // `newLatLngBounds` puede fallar si el mapa todavía no tiene su tamaño
    // final layouteado justo tras `onMapCreated` — un reintento tras un
    // frame alcanza. Mismo patrón que `mapa_ruta_card.dart` y
    // `viaje_cliente_screen.dart`, que ya tropezaron con esto.
    if (await _tryFit(generation)) return;
    await Future.delayed(const Duration(milliseconds: 300));
    // `generation` descarta este reintento si mientras dormía se disparó
    // otro encuadre (llegó el GPS, o el conductor tocó el botón de centrar):
    // sin esto, un intento viejo volvía a mover la cámara a un encuadre ya
    // superado —sin el conductor, p. ej.— y encima reseteaba
    // `_fitIncludedDriver`, dejando el mapa mal para toda la preview.
    if (generation != _fitGen) return;
    await _tryFit(generation);
    // Si vuelve a fallar NO se marca `_fitIncludedDriver`: así el
    // re-encuadre automático de `didUpdateWidget` (cuando llegue el GPS)
    // sigue disponible en vez de quedar deshabilitado por un intento fallido.
  }

  /// Un intento de encuadre. Recalcula los points en el momento (no los
  /// captura antes del delay) para que el reintento use el estado vigente.
  Future<bool> _tryFit(int generation) async {
    final controller = _controller;
    if (controller == null || !mounted) return false;
    final points = _points;
    if (points.isEmpty) return false;

    final includesDriver = widget.driver != null;
    final update = points.length < 2
        ? _mapService.cameraToPosition(points.first, zoom: _singlePointZoom)
        : _mapService.cameraToBoundsFromPoints(points, padding: _cameraPadding);
    if (update == null) return false;

    try {
      await controller.animateCamera(update);
    } catch (_) {
      // Best-effort: si falla del todo, el conductor encuadra a mano con
      // gestos o con el botón de centrar.
      return false;
    }
    // El controller pudo quedar obsoleto durante la animación (mapa
    // remontado), o pudo arrancar un encuadre más nuevo: en esos casos no
    // se toca el flag, que es de la última cámara aplicada.
    if (generation == _fitGen && identical(_controller, controller)) {
      _fitIncludedDriver = includesDriver;
    }
    return true;
  }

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
        GoogleMap(
          initialCameraPosition: CameraPosition(
            target: driver ?? pickup,
            zoom: 15,
          ),
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: false,
          style: isDark ? MapStyle.googleMapJson : null,
          // El encuadre y el logo de Google quedan por encima de la hoja.
          padding: const EdgeInsets.only(
            bottom: RequestPreviewMap.sheetOverlap,
          ),
          markers: markers,
          polylines: polylines,
          onMapCreated: (controller) {
            _controller = controller;
            // Post-frame: `onMapCreated` dispara antes de que el mapa tenga
            // su tamaño final, y `newLatLngBounds` falla sin layout.
            WidgetsBinding.instance.addPostFrameCallback((_) => _fitToPoints());
          },
        ),
        Positioned(
          bottom: RequestPreviewMap.sheetOverlap + 12,
          right: 12,
          child: FloatingActionButton(
            heroTag: 'centrarPreviewSolicitud',
            mini: true,
            backgroundColor: context.palette.surface,
            foregroundColor: context.palette.textPrimary,
            onPressed: _fitToPoints,
            child: const Icon(Icons.center_focus_strong),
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
