import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';

import 'leg_camera.dart';
import 'map_button_colors.dart';

/// Mapa en vivo del viaje, el mismo para el cliente y el conductor: el
/// vehículo, hacia dónde va ahora y el camino que le falta. La cámara mira
/// del vehículo hacia su destino y lo sigue hasta que el usuario mueve el
/// mapa; "Centrar mapa" o el siguiente tramo la retoman. Con [centerTarget], el destino se queda
/// quieto en el centro y se ve al vehículo acercarse.
class TripMap extends StatefulWidget {
  const TripMap({
    super.key,
    required this.vehicle,
    required this.target,
    required this.route,
    this.heading,
    this.isMoto = false,
    this.vehicle3d = false,
    this.targetIsDestination = false,
    this.centerTarget = false,
    this.covered = EdgeInsets.zero,
  });

  /// `null` hasta que llega la primera posición del conductor.
  final LatLng? vehicle;

  /// Punto de recogida o, con el pasajero a bordo, el destino.
  final LatLng target;
  final bool targetIsDestination;

  /// El cliente que espera: [target] fijo en el centro y el mapa mirando hacia
  /// el vehículo, que viene desde arriba.
  final bool centerTarget;

  /// Camino que falta, del vehículo a [target]. Vacío mientras se traza.
  final List<LatLng> route;

  /// Hacia dónde mira el vehículo; sin él, hacia [target].
  final double? heading;
  final bool isMoto;

  /// Carro o moto en 3D, más grande. El dibujo muestra un costado: se voltea
  /// para que las ruedas queden siempre abajo.
  final bool vehicle3d;

  /// Lo que tapan del mapa las tarjetas que van encima.
  final EdgeInsets covered;

  /// Si el dibujo 3D va volteado: al ir hacia la derecha de la pantalla.
  /// Subiendo o bajando casi recto conserva el lado ([current]) para no
  /// voltearse a cada rato.
  @visibleForTesting
  static bool facesRight(
    double heading,
    double cameraBearing, {
    required bool current,
  }) {
    final side = math.sin((heading - cameraBearing) * math.pi / 180);
    return side.abs() < 0.2 ? current : side > 0;
  }

  /// Cuánto avanza el vehículo antes de reacomodar la cámara: no en cada punto
  /// del GPS, y más seguido al acercarse, para que el punto de recogida quede
  /// centrado cuando llegue.
  @visibleForTesting
  static double followMeters(LatLng vehicle, LatLng target) =>
      (MapHelper.distanceMeters(vehicle, target) / 3).clamp(15.0, 80.0);

  /// Con [centerTarget], cuándo cambiar el acercamiento: si el vehículo se va
  /// a salir de la vista, o si ya recorrió la mitad de lo que se veía. Entre
  /// uno y otro el mapa no se mueve y se nota que se acerca.
  @visibleForTesting
  static bool needsZoom(double framed, double needed) =>
      needed < framed - 0.2 || needed > framed + 1;

  @override
  State<TripMap> createState() => _TripMapState();
}

class _TripMapState extends State<TripMap> {
  static const _turn = Duration(milliseconds: 900);

  /// Cada cuánto avanza el vehículo hacia su posición real. 10 por segundo:
  /// cada cuadro cruza al mapa nativo y esta pantalla dura todo el viaje.
  static const _frame = Duration(milliseconds: 100);

  /// Parte de lo que falta que recorre en cada cuadro: se asienta en ~1 s.
  static const _ease = 0.3;

  /// Más lejos no venía moviéndose a la vista: aparece en su sitio.
  static const double _maxGlideMeters = 1000;

  /// Más cerca, el rumbo entre los dos puntos es ruido del GPS.
  static const double _minBearingMeters = 40;

  GoogleMapController? _controller;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;

  /// Los mismos, volteados. Solo con [TripMap.vehicle3d].
  BitmapDescriptor? _carIconRight;
  BitmapDescriptor? _motoIconRight;
  bool _facesRight = false;
  double _cameraBearing = 0;
  BitmapDescriptor? _pickupIcon;
  BitmapDescriptor? _destinationIcon;
  bool _loadingIcons = false;

  /// Dónde se dibuja el vehículo ahora mismo, camino a su posición real.
  LatLng? _shown;
  double _shownHeading = 0;
  Timer? _glide;

  bool _following = true;
  Offset? _touchStart;
  LatLng? _framedVehicle;
  double? _bearing;
  LatLng? _bearingTarget;
  Size? _framedSize;
  double? _framedZoom;
  int _fitGeneration = 0;

  double get _heading {
    final heading = widget.heading;
    if (heading != null) return heading;
    final vehicle = widget.vehicle;
    return vehicle == null
        ? 0
        : ProyeccionMercator.bearingDegrees(vehicle, widget.target);
  }

  @override
  void initState() {
    super.initState();
    _shown = widget.vehicle;
    _shownHeading = _heading;
    _cameraBearing = _initialBearing;
    _updateSide();
  }

  double get _initialBearing {
    final vehicle = widget.vehicle;
    return vehicle == null ? 0 : _bearingFrom(vehicle);
  }

  /// Qué queda arriba en la pantalla: el destino o, para el cliente que
  /// espera, el vehículo que viene.
  double _bearingFrom(LatLng vehicle) => widget.centerTarget
      ? ProyeccionMercator.bearingDegrees(widget.target, vehicle)
      : ProyeccionMercator.bearingDegrees(vehicle, widget.target);

  void _updateSide() => _facesRight = TripMap.facesRight(
    _shownHeading,
    _cameraBearing,
    current: _facesRight,
  );

  void _onCameraMove(CameraPosition position) {
    _cameraBearing = position.bearing;
    final before = _facesRight;
    _updateSide();
    if (before != _facesRight) setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_loadingIcons) {
      _loadingIcons = true;
      _loadIcons(MediaQuery.devicePixelRatioOf(context));
    }
  }

  @override
  void didUpdateWidget(covariant TripMap old) {
    super.didUpdateWidget(old);
    _moveVehicle();
    // Otro tramo: lo que el usuario movió era para mirar el anterior.
    if (old.target != widget.target) _following = true;
    if (!_following) return;
    if (old.covered != widget.covered) {
      // Cuando el mapa ya conoce su nuevo margen: la cámara se centra en él.
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
      return;
    }
    final vehicle = widget.vehicle;
    final changed =
        old.target != widget.target ||
        // Se compara el final: el principio se va gastando al avanzar.
        (widget.route.isNotEmpty &&
            (old.route.isEmpty || old.route.last != widget.route.last)) ||
        (vehicle != null && _outOfFrame(vehicle));
    if (changed) _fit();
  }

  /// El vehículo ya se movió lo suficiente para reacomodar la cámara.
  bool _outOfFrame(LatLng vehicle) {
    final framed = _framedVehicle;
    if (framed == null) return true;
    if (widget.centerTarget) {
      // Se guardan junto con [_framedVehicle], en [_tryFit].
      final needed = _camera(vehicle, _framedSize!).zoom;
      return TripMap.needsZoom(_framedZoom!, needed);
    }
    return MapHelper.distanceMeters(framed, vehicle) >
        TripMap.followMeters(vehicle, widget.target);
  }

  CameraPosition _camera(LatLng from, Size size) => legCamera(
    [from, ...widget.route, widget.target],
    from: from,
    to: widget.target,
    size: size,
    bearing: _bearing,
    centerTarget: widget.centerTarget,
  );

  // ── Vehículo ─────────────────────────────────────────────────────────────

  void _moveVehicle() {
    final vehicle = widget.vehicle;
    final shown = _shown;
    if (vehicle == null) return;
    if (shown == null ||
        MediaQuery.disableAnimationsOf(context) ||
        MapHelper.distanceMeters(shown, vehicle) > _maxGlideMeters) {
      _shown = vehicle;
      _shownHeading = _heading;
      _updateSide();
      return;
    }
    if (_arrived(shown, vehicle)) return;
    // El reloj solo corre mientras se mueve.
    _glide ??= Timer.periodic(_frame, (timer) {
      final vehicle = widget.vehicle!;
      final from = _shown!;
      setState(() {
        if (_arrived(from, vehicle)) {
          _shown = vehicle;
          _shownHeading = _heading;
          timer.cancel();
          _glide = null;
        } else {
          _shown = LatLng(
            from.latitude + (vehicle.latitude - from.latitude) * _ease,
            from.longitude + (vehicle.longitude - from.longitude) * _ease,
          );
          _shownHeading = MapHelper.lerpAngle(_shownHeading, _heading, _ease);
        }
        _updateSide();
      });
    });
  }

  /// Ya se ve donde está y mirando hacia donde va.
  bool _arrived(LatLng shown, LatLng vehicle) {
    final turn = ((_heading - _shownHeading + 540) % 360 - 180).abs();
    return turn < 2 && MapHelper.distanceMeters(shown, vehicle) < 0.5;
  }

  Future<void> _loadIcons(double dpr) async {
    Future<BitmapDescriptor?> asset(
      String name,
      Size size, {
      bool mirrored = false,
    }) => MarkerIconHelper.fromAsset(
      'assets/img/$name.png',
      size: size,
      devicePixelRatio: dpr,
      mirrored: mirrored,
    );
    final in3d = widget.vehicle3d;
    final vehicle = Size.square(in3d ? 56 : 42);
    final car = in3d ? 'icon_carro' : 'icon_mapa';
    final moto = in3d ? 'icon_moto' : 'icon_mapa_moto';
    const pin = Size(32, 42);
    final icons = await Future.wait([
      asset(car, vehicle),
      asset(moto, vehicle),
      asset('pin_user', pin),
      asset('pin_meta', pin),
      if (in3d) ...[
        asset(car, vehicle, mirrored: true),
        asset(moto, vehicle, mirrored: true),
      ],
    ]);
    if (!mounted) return;
    setState(() {
      _carIcon = icons[0];
      _motoIcon = icons[1];
      _pickupIcon = icons[2];
      _destinationIcon = icons[3];
      if (in3d) {
        _carIconRight = icons[4];
        _motoIconRight = icons[5];
      }
    });
  }

  // ── Cámara ───────────────────────────────────────────────────────────────

  void _recenter() {
    _following = true;
    _fit();
  }

  /// El mapa puede no tener aún su tamaño final justo tras crearse: un
  /// reintento tras un instante alcanza. [_fitGeneration] descarta los viejos.
  Future<void> _fit() async {
    final generation = ++_fitGeneration;
    if (await _tryFit()) return;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (generation == _fitGeneration) await _tryFit();
  }

  Future<bool> _tryFit() async {
    final controller = _controller;
    if (controller == null || !mounted) return false;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final target = widget.target;
    final vehicle = widget.vehicle;
    // Antes de animar: si no, cada punto del GPS reiniciaría el movimiento.
    _framedVehicle = vehicle;
    final from = vehicle ?? target;
    // Con el objetivo fijo, el giro se decide una vez por tramo.
    final turn = widget.centerTarget
        ? vehicle != null && _bearingTarget != target
        : _bearing == null ||
              MapHelper.distanceMeters(from, target) > _minBearingMeters;
    if (turn) {
      _bearing = _bearingFrom(from);
      _bearingTarget = target;
    }
    final size = widget.covered.deflateSize(box.size);
    final camera = _camera(from, size);
    _framedSize = size;
    _framedZoom = camera.zoom;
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

  // ── Vista ────────────────────────────────────────────────────────────────

  /// El camino se ajusta a la calle más cercana: se agregan los puntos
  /// exactos para que toque los íconos. Al cambiar de tramo, hasta que llega
  /// el nuevo, el que queda no lleva al objetivo y no se une a él.
  List<LatLng> get _path {
    final route = widget.route;
    if (route.length < 2) return const [];
    return [
      ?_shown,
      ...route,
      if (MapHelper.distanceMeters(route.last, widget.target) < 200)
        widget.target,
    ];
  }

  BitmapDescriptor? get _vehicleIcon {
    if (widget.vehicle3d && _facesRight) {
      return widget.isMoto ? _motoIconRight : _carIconRight;
    }
    return widget.isMoto ? _motoIcon : _carIcon;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shown = _shown;
    final path = _path;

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
              target: widget.centerTarget
                  ? widget.target
                  : shown ?? widget.target,
              zoom: 15,
              bearing: _initialBearing,
            ),
            onCameraMove: widget.vehicle3d ? _onCameraMove : null,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: false,
            tiltGesturesEnabled: false,
            style: isDark ? MapStyle.googleMapJson : null,
            padding: widget.covered,
            markers: {
              if (shown != null)
                Marker(
                  markerId: const MarkerId('vehiculo'),
                  position: shown,
                  anchor: const Offset(0.5, 0.5),
                  // Pegado al mapa: el rumbo vale aunque la cámara gire.
                  flat: true,
                  rotation: _shownHeading,
                  zIndexInt: 1,
                  icon:
                      _vehicleIcon ??
                      BitmapDescriptor.defaultMarkerWithHue(
                        BitmapDescriptor.hueAzure,
                      ),
                ),
              Marker(
                markerId: const MarkerId('objetivo'),
                position: widget.target,
                anchor: const Offset(0.5, 1),
                icon:
                    (widget.targetIsDestination
                        ? _destinationIcon
                        : _pickupIcon) ??
                    BitmapDescriptor.defaultMarker,
                infoWindow: InfoWindow(
                  title: widget.targetIsDestination
                      ? 'Destino'
                      : 'Punto de recogida',
                ),
              ),
            },
            polylines: {
              if (path.isNotEmpty)
                Polyline(
                  polylineId: const PolylineId('camino'),
                  points: path,
                  color: AppColores.primary,
                  width: 5,
                ),
            },
            onMapCreated: (controller) {
              _controller = controller;
              // Post-frame: `onMapCreated` llega antes que el tamaño final.
              WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
            },
          ),
        ),
        Positioned(
          right: 12,
          bottom: 12 + widget.covered.bottom,
          child: _MapButton(
            tooltip: 'Centrar mapa',
            icon: Icons.my_location_rounded,
            onPressed: _recenter,
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _glide?.cancel();
    _controller = null;
    super.dispose();
  }
}

/// Velo sobre el mapa mientras llega el viaje.
class TripMapLoading extends StatelessWidget {
  const TripMapLoading({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.palette.background.withValues(alpha: 0.6),
    child: const Center(child: CircularProgressIndicator()),
  );
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = mapButtonColors(context);
    return Material(
      color: colors.background,
      shape: const CircleBorder(),
      elevation: 3,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: colors.foreground),
      ),
    );
  }
}
