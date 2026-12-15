import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/core/widgets/map_button_colors.dart';

import 'price_tag_icon.dart';
import 'price_tag_layout.dart';
import 'sonar_wave.dart';

/// Mapa del inicio: el conductor y el valor de cada solicitud sobre su
/// recogida. Se puede mover; al llegar una solicitud la cámara se abre sola
/// hasta mostrarla.
class DriverIdleMap extends StatefulWidget {
  const DriverIdleMap({
    super.key,
    required this.position,
    this.isReady = true,
    this.isConnected = false,
    this.isVisible = true,
    this.isMoto = false,
    this.requests = const [],
    this.isNew,
    this.onRequestTap,
    this.padding = EdgeInsets.zero,
  });

  final Coordinates? position;

  /// Falso mientras el inicio sigue tapado: la cámara se acomoda sin animar.
  final bool isReady;
  final bool isConnected;

  /// Falso con otra pestaña o una solicitud abierta encima.
  final bool isVisible;
  final bool isMoto;
  final List<OpenTripRequest> requests;
  final bool Function(OpenTripRequest request)? isNew;
  final ValueChanged<OpenTripRequest>? onRequestTap;

  /// Lo que tapan la cabecera y la hoja: la cámara se centra en el resto.
  final EdgeInsets padding;

  static const driverZoom = 16.0;

  static LatLng _latLng(Coordinates p) => LatLng(p.latitude, p.longitude);

  /// Cámara que muestra al conductor y todas las solicitudes en [size].
  static CameraPosition cameraFor(
    Coordinates driver,
    List<OpenTripRequest> requests,
    Size size,
  ) {
    if (requests.isEmpty) {
      return CameraPosition(target: _latLng(driver), zoom: driverZoom);
    }
    final points = [
      _latLng(driver),
      for (final r in requests) _latLng(r.pickup),
    ];
    final lats = points.map((p) => p.latitude);
    final lngs = points.map((p) => p.longitude);
    final center = LatLng(
      (lats.reduce(math.min) + lats.reduce(math.max)) / 2,
      (lngs.reduce(math.min) + lngs.reduce(math.max)) / 2,
    );
    return CameraPosition(
      target: center,
      zoom: ProyeccionMercator.boundsZoomRotado(
        points,
        center: center,
        rotacionRad: 0,
        widthPx: size.width,
        heightPx: size.height,
        zoomMax: driverZoom,
        // El valor es más ancho que su punto y va por encima de él.
        margenHorizontal: 110,
        margenVertical: 110,
      ),
    );
  }

  @override
  State<DriverIdleMap> createState() => _DriverIdleMapState();
}

class _DriverIdleMapState extends State<DriverIdleMap>
    with SingleTickerProviderStateMixin {
  /// Lo que tarda la hoja en subir o bajar: se encuadra cuando el espacio
  /// libre ya es el definitivo.
  static const _settle = Duration(milliseconds: 280);
  static const _move = Duration(milliseconds: 900);

  GoogleMapController? _controller;
  Timer? _fitTimer;
  Size _size = Size.zero;

  /// Hasta que el conductor mueve el mapa con el dedo. Vuelve con el botón de
  /// centrar o al llegar una solicitud.
  bool _following = true;

  /// Ya se encuadró con el inicio listo; de ahí en adelante se anima.
  bool _framed = false;

  /// Acercamiento con el que se repartieron los valores.
  double _zoom = DriverIdleMap.driverZoom;
  Offset? _touchStart;

  /// Para que la onda siga al conductor mientras el mapa se mueve.
  final _camera = ValueNotifier<CameraPosition?>(null);

  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;
  final _tagIcons = <String, BitmapDescriptor?>{};

  /// Aparición suave de los valores que acaban de llegar.
  late final AnimationController _appear;
  final _appearing = <String>{};

  @override
  void initState() {
    super.initState();
    // Aquí y no al declararlo: sin GPS no se usa, y se crearía en `dispose`.
    _appear = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      value: 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadVehicleIcons();
    _loadTagIcons();
  }

  @override
  void didUpdateWidget(DriverIdleMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadTagIcons();

    final before = {for (final r in oldWidget.requests) r.id};
    final now = {for (final r in widget.requests) r.id};
    final arrived = now.difference(before);
    if (arrived.isNotEmpty) {
      _appearing
        ..clear()
        ..addAll(arrived);
      _appear.forward(from: 0);
      if (!_following) _following = true;
    }
    final changed =
        arrived.isNotEmpty ||
        before.length != now.length ||
        oldWidget.position != widget.position ||
        oldWidget.padding != widget.padding ||
        oldWidget.isVisible != widget.isVisible ||
        oldWidget.isReady != widget.isReady;
    if (changed) _scheduleFit();
  }

  @override
  void dispose() {
    _fitTimer?.cancel();
    _appear.dispose();
    _camera.dispose();
    super.dispose();
  }

  void _scheduleFit() {
    _fitTimer?.cancel();
    _fitTimer = Timer(_settle, _fit);
  }

  Future<void> _fit() async {
    final controller = _controller;
    final position = widget.position;
    if (!mounted || !_following || !widget.isVisible) return;
    if (controller == null || position == null) return;
    final camera = DriverIdleMap.cameraFor(
      position,
      widget.requests,
      widget.padding.deflateSize(_size),
    );
    final update = CameraUpdate.newCameraPosition(camera);
    _setZoom(camera.zoom);
    final animate = _framed;
    _framed = widget.isReady;
    try {
      animate
          ? await controller.animateCamera(update, duration: _move)
          : await controller.moveCamera(update);
    } catch (_) {
      // El mapa aún no estaba listo o ya se cerró: queda donde estaba.
    }
  }

  bool _loadingVehicles = false;

  Future<void> _loadVehicleIcons() async {
    if (_loadingVehicles) return;
    _loadingVehicles = true;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final icons = await Future.wait([
      for (final name in ['icon_mapa', 'icon_mapa_moto'])
        MarkerIconHelper.fromAsset(
          'assets/img/$name.png',
          size: const Size(42, 42),
          devicePixelRatio: dpr,
        ),
    ]);
    if (!mounted) return;
    setState(() {
      _carIcon = icons[0];
      _motoIcon = icons[1];
    });
  }

  static const _labeledNearby = 3;

  bool _isNew(OpenTripRequest r) => widget.isNew?.call(r) ?? false;

  /// Con valor a la vista: las nuevas y las más cercanas; el resto, un punto.
  Map<String, PriceTag> _layoutTags() {
    final position = widget.position;
    if (position == null) return const {};
    final requests = widget.requests;
    var nearby = 0;
    final tags = layoutPriceTags(
      [
        for (final r in requests)
          ProyeccionMercator.pixelOffset(
            center: DriverIdleMap._latLng(position),
            point: DriverIdleMap._latLng(r.pickup),
            zoom: _zoom,
          ),
      ],
      {
        for (final (i, r) in requests.indexed)
          if (r.fare != null && (_isNew(r) || nearby++ < _labeledNearby)) i,
      },
    );
    return {
      for (final (i, r) in requests.indexed)
        r.id: r.fare == null ? PriceTag.dot : tags[i],
    };
  }

  String _tagKey(OpenTripRequest r, PriceTag tag) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (tag == PriceTag.dot) return 'dot|$isDark';
    return '${r.fare?.round()}|${_isNew(r)}|$isDark|${tag.name}';
  }

  void _loadTagIcons() {
    final palette = context.palette;
    final colors = mapButtonColors(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final tags = _layoutTags();
    for (final r in widget.requests) {
      final tag = tags[r.id] ?? PriceTag.dot;
      final key = _tagKey(r, tag);
      if (_tagIcons.containsKey(key)) continue;
      _tagIcons[key] = null;
      final highlighted = _isNew(r);
      final icon = tag == PriceTag.dot
          ? requestDotIcon(
              color: palette.textPrimary,
              border: palette.surface,
              devicePixelRatio: dpr,
            )
          : priceTagIcon(
              '\$${formatCurrency(r.fare!)}',
              background: highlighted ? AppColores.primary : colors.background,
              foreground: highlighted ? AppColores.ink900 : colors.foreground,
              stem: palette.textPrimary,
              devicePixelRatio: dpr,
              below: tag == PriceTag.below,
            );
      icon.then((icon) {
        if (mounted) setState(() => _tagIcons[key] = icon);
      });
    }
  }

  /// Al acercar o alejar el mapa cambia qué valores chocan.
  void _setZoom(double zoom) {
    if ((zoom - _zoom).abs() < 0.05) return;
    setState(() => _zoom = zoom);
    _loadTagIcons();
  }

  Set<Marker> _markers(LatLng driver) {
    final tags = _layoutTags();
    return {
      Marker(
        markerId: const MarkerId('conductor'),
        position: driver,
        anchor: const Offset(0.5, 0.5),
        consumeTapEvents: true,
        icon:
            (widget.isMoto ? _motoIcon : _carIcon) ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange),
      ),
      // De la más a la menos importante: si se enciman, arriba la primera.
      for (final (i, r) in widget.requests.indexed)
        if (_tagIcons[_tagKey(r, tags[r.id] ?? PriceTag.dot)] case final icon?)
          Marker(
            markerId: MarkerId(r.id),
            position: DriverIdleMap._latLng(r.pickup),
            anchor: switch (tags[r.id]) {
              PriceTag.above => const Offset(0.5, 1),
              PriceTag.below => const Offset(0.5, 0),
              _ => const Offset(0.5, 0.5),
            },
            zIndexInt: widget.requests.length - i,
            alpha: _appearing.contains(r.id)
                ? Curves.easeOut.transform(_appear.value)
                : 1,
            consumeTapEvents: true,
            onTap: () => widget.onRequestTap?.call(r),
            icon: icon,
          ),
    };
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _touchStart;
    if (!_following || start == null) return;
    if ((event.position - start).distance > 12) {
      _fitTimer?.cancel();
      setState(() => _following = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final position = widget.position;
    if (position == null) {
      return _Loading(padding: widget.padding);
    }
    final driver = DriverIdleMap._latLng(position);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerDown: (e) => _touchStart = e.position,
              onPointerMove: _onPointerMove,
              child: AnimatedBuilder(
                animation: _appear,
                builder: (context, _) => GoogleMap(
                  initialCameraPosition: CameraPosition(
                    target: driver,
                    zoom: DriverIdleMap.driverZoom,
                  ),
                  padding: widget.padding,
                  style: isDark ? MapStyle.googleMapJson : null,
                  markers: _markers(driver),
                  // Siempre norte arriba: la onda se ubica con esa cuenta.
                  rotateGesturesEnabled: false,
                  tiltGesturesEnabled: false,
                  compassEnabled: false,
                  mapToolbarEnabled: false,
                  myLocationButtonEnabled: false,
                  zoomControlsEnabled: false,
                  onCameraMove: (camera) => _camera.value = camera,
                  onCameraIdle: () => _setZoom(_camera.value?.zoom ?? _zoom),
                  onMapCreated: (controller) {
                    _controller = controller;
                    _scheduleFit();
                  },
                ),
              ),
            ),
            // Se monta al destaparse: la onda sale una vez y se tiene que ver.
            if (widget.isReady && widget.isConnected) _sonar(driver),
            if (!_following)
              Positioned(
                right: 16,
                bottom: widget.padding.bottom + 16,
                child: Material(
                  color: mapButtonColors(context).background,
                  shape: const CircleBorder(),
                  elevation: 3,
                  shadowColor: Colors.black45,
                  child: IconButton(
                    tooltip: 'Centrar el mapa',
                    icon: Icon(
                      Icons.my_location_rounded,
                      color: mapButtonColors(context).foreground,
                    ),
                    onPressed: () {
                      setState(() => _following = true);
                      _fit();
                    },
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _sonar(LatLng driver) => ValueListenableBuilder(
    valueListenable: _camera,
    child: SonarWave(isVisible: widget.isVisible),
    builder: (context, camera, wave) {
      final middle = widget.padding.deflateRect(Offset.zero & _size).center;
      final point = camera == null
          ? middle
          : middle +
                ProyeccionMercator.pixelOffset(
                  center: camera.target,
                  point: driver,
                  zoom: camera.zoom,
                );
      return Positioned(
        left: point.dx,
        top: point.dy,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: wave,
        ),
      );
    },
  );
}

class _Loading extends StatelessWidget {
  const _Loading({required this.padding});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    color: context.palette.grey300.withValues(alpha: 0.35),
    padding: padding,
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
