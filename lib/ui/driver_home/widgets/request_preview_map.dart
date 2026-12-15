import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/services/map_service_adapter.dart' as adapter;
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Mitad superior de la tarjeta de previsualización: `GoogleMap` real (no la
/// imagen estática de `MapaPrevisualizacionSolicitud`) — el conductor puede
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
  void initState() {
    super.initState();
    _loadIcons();
  }

  @override
  void didUpdateWidget(covariant RequestPreviewMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isMoto != widget.isMoto) _loadIcons();
    if (!_fitIncludedDriver &&
        widget.driver != null &&
        oldWidget.driver == null) {
      _fitToPoints();
    }
  }

  Future<void> _loadIcons() async {
    final icons = await Future.wait([
      MarkerIconHelper.fromAsset(
        widget.isMoto
            ? 'assets/img/icono_moto.png'
            : 'assets/img/icono_carro.png',
        size: const Size(40, 40),
      ),
      // Badge de persona, no el pin/gota de marca: es un cliente esperando,
      // no un punto de interés genérico — mismo lenguaje visual que el
      // badge de bandera del destino, distinto color (naranja de marca
      // sólido, el mismo de la traza de recogida) para diferenciarlos.
      MarkerIconHelper.fromIcon(
        Icons.person,
        44,
        // Oscuro sobre el naranja (blanco quedaba en 2.6:1); el borde blanco
        // lo sigue separando del mapa.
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
    ]);
    if (!mounted) return;
    setState(() {
      _carIcon = icons[0];
      _clientIcon = icons[1];
      _flagIcon = icons[2];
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
    final pickup = _latLng(widget.pickup);
    final driver = widget.driver == null ? null : _latLng(widget.driver!);
    final destination = widget.destination == null
        ? null
        : _latLng(widget.destination!);

    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('cliente'),
        position: pickup,
        anchor: const Offset(0.5, 0.5),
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
              _carIcon ??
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
          anchor: const Offset(0.5, 0.5),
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
          color: AppColores.primary,
          width: 5,
        ),
      // Mismo naranja de marca que la recogida, más claro — se lee como "un
      // solo viaje" en vez de un color ajeno, diferenciable por intensidad.
      if (widget.tripRoute.length >= 2)
        Polyline(
          polylineId: const PolylineId('viaje'),
          points: widget.tripRoute.map(_latLng).toList(),
          color: AppColores.brand200,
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
          style: Theme.of(context).brightness == Brightness.dark
              ? MapStyle.googleMapJson
              : null,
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
          bottom: 12,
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
