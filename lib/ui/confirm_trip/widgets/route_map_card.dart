import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import 'package:taxi_app/caracteristicas/disponibilidad_conductores/presentacion/aviso_disponibilidad_en_vivo.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/core/utils/proyeccion_mercator.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/widgets/MapaGoogle.dart';

import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Tarjeta del mapa: marcador de origen (ícono de vehículo, según
/// `tipoVehiculo`) + marcador de destino (pin) + ruta trazada entre ambos.
/// Encuadra la cámara automáticamente para que los dos marcadores queden
/// visibles sin que el usuario tenga que mover el mapa con gestos.
///
/// Después del encuadre, el mapa se orienta en la dirección origen → destino
/// y con perspectiva (inclinado), así el recorrido se lee "hacia arriba".
/// Tocar y arrastrar el mapa suelta el seguimiento; el botón "Orientar" lo
/// retoma y el de brújula vuelve a norte arriba. (Antes seguía la brújula
/// del teléfono con `flutter_compass`; se retiró para no cargar la app con
/// un plugin y un stream de sensor más.)
class RouteMapCard extends StatefulWidget {
  const RouteMapCard({super.key});

  @override
  State<RouteMapCard> createState() => _MapaRutaCardState();
}

class _MapaRutaCardState extends State<RouteMapCard> {
  static const double _boundsPadding = 72;

  GoogleMapController? _controller;
  BitmapDescriptor? _destIcon;
  BitmapDescriptor? _carIcon;
  BitmapDescriptor? _motoIcon;

  /// Rumbo actual del mapa — alimenta el botón de brújula (visible mientras
  /// el usuario rotó el mapa con gestos) y la rotación del ícono de la
  /// brújula, igual que en `viaje_cliente_screen.dart`.
  final ValueNotifier<double> _bearingNotifier = ValueNotifier<double>(0);

  // ── Perspectiva orientada a la ruta ───────────────────────────────────
  static const double _inclinacion = 45;

  /// Giro e inclinación en un solo movimiento suave, no un salto.
  static const Duration _duracionGiro = Duration(milliseconds: 1100);

  final ValueNotifier<bool> _siguiendo = ValueNotifier<bool>(true);
  bool _vistaLista = false;
  bool? _rutaCargandoAntes;
  Offset? _inicioToque;

  @override
  void initState() {
    super.initState();
    _cargarIconos();
  }

  /// Rumbo a mostrar arriba: la dirección de la ruta (origen → destino).
  double _rumboObjetivo() {
    final vm = context.read<ConfirmTripViewModel>();
    return ProyeccionMercator.bearingDegrees(
      vm.origin.position,
      vm.destination.position,
    );
  }

  /// Origen, destino y todos los puntos del trazado: el encuadre tiene que
  /// contener la ruta completa, no solo sus extremos (una ruta que rodea
  /// una manzana se sale del recuadro de inicio-fin).
  List<LatLng> _puntosRuta() {
    final vm = context.read<ConfirmTripViewModel>();
    return [
      vm.origin.position,
      vm.destination.position,
      for (final p in vm.polylines) ...p.points,
    ];
  }

  /// Centro del recuadro de la ruta completa.
  LatLng _centro(List<LatLng> puntos) {
    var minLat = puntos.first.latitude, maxLat = minLat;
    var minLng = puntos.first.longitude, maxLng = minLng;
    for (final p in puntos) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    return LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
  }

  /// Zoom más cercano en el que la ruta completa entra en el mapa **con el
  /// rumbo dado** (al rotar, lo que cabe cambia). Margen vertical mayor que
  /// el horizontal: con la inclinación, la parte de abajo se ve más grande.
  double? _zoomPara(double rumbo, List<LatLng> puntos, LatLng centro) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return ProyeccionMercator.boundsZoomRotado(
      puntos,
      center: centro,
      rotacionRad: ProyeccionMercator.rotacionParaRumboArriba(rumbo),
      widthPx: box.size.width,
      heightPx: box.size.height,
      margenHorizontal: 70,
      margenVertical: 130,
      zoomMax: 17.5,
    );
  }

  Future<void> _aplicarRumbo() async {
    final controller = _controller;
    if (!mounted || !_vistaLista || !_siguiendo.value || controller == null) {
      return;
    }
    final rumbo = _rumboObjetivo();
    final puntos = _puntosRuta();
    final centro = _centro(puntos);
    final zoom = _zoomPara(rumbo, puntos, centro);
    if (zoom == null) return;
    try {
      await controller.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: centro,
            zoom: zoom,
            bearing: rumbo,
            tilt: _inclinacion,
          ),
        ),
        duration: _duracionGiro,
      );
    } catch (e, st) {
      // Mapa desmontado mientras animaba (se cerró la pantalla).
      if (identical(_controller, controller)) {
        ErrorReporter.report(e, st, reason: 'mapa_ruta_card: orientar');
      }
    }
  }

  /// Primera vista con perspectiva. Si la ruta aún se está trazando se
  /// espera a que llegue: girar ahora y otra vez al llegar el trazado se
  /// veía como dos saltos de cámara seguidos.
  Future<void> _iniciarVista() async {
    if (!mounted) return;
    _vistaLista = true;
    if (context.read<ConfirmTripViewModel>().isLoadingRoute) return;
    if (_siguiendo.value) {
      await _aplicarRumbo();
    } else {
      await _fitBounds();
    }
  }

  void _pausarSeguimiento() {
    if (!_siguiendo.value) return;
    _siguiendo.value = false;
  }

  void _reanudarSeguimiento() {
    _siguiendo.value = true;
    unawaited(_aplicarRumbo());
  }

  // `MarkerIconHelper.fromAsset` (a diferencia de `BitmapDescriptor.asset`)
  // ajusta el asset con `BoxFit.contain` dentro del tamaño pedido en vez de
  // estirarlo — `icon_mapa.png`/`icon_mapa_moto.png` son angostos (vista
  // cenital, no cuadrados), así que pedirlos en una caja cuadrada con `BitmapDescriptor
  // .asset` los deformaba (se veían anchos/aplastados en el mapa).
  Future<void> _cargarIconos() async {
    try {
      final dpr = WidgetsBinding
          .instance
          .platformDispatcher
          .views
          .first
          .devicePixelRatio;
      final results = await Future.wait([
        MarkerIconHelper.fromAsset(
          'assets/img/map_pin_red.png',
          size: const Size(48, 48),
          devicePixelRatio: dpr,
        ),
        MarkerIconHelper.fromAsset(
          'assets/img/icon_mapa.png',
          size: const Size(40, 40),
          devicePixelRatio: dpr,
        ),
        MarkerIconHelper.fromAsset(
          'assets/img/icon_mapa_moto.png',
          size: const Size(40, 40),
          devicePixelRatio: dpr,
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _destIcon = results[0];
        _carIcon = results[1];
        _motoIcon = results[2];
      });
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'mapa_ruta_card');
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    _controller = controller;
    _vistaLista = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => _iniciarVista());
  }

  /// Encuadra la cámara al bounding box de origen+destino. `newLatLngBounds`
  /// (a diferencia de `newCameraPosition`) puede fallar si el mapa todavía
  /// no tiene su tamaño final layouteado justo tras `onMapCreated` — un
  /// reintento tras el siguiente frame alcanza.
  Future<void> _fitBounds() async {
    final controller = _controller;
    if (controller == null || !mounted) return;
    final bounds = context.read<ConfirmTripViewModel>().bounds;
    final update = CameraUpdate.newLatLngBounds(bounds, _boundsPadding);
    try {
      await controller.animateCamera(update);
    } catch (_) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (!mounted || !identical(_controller, controller)) return;
      try {
        await controller.animateCamera(update);
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'mapa_ruta_card');
      }
    }
  }

  /// Botón de brújula: restablece norte arriba (`_fitBounds` deja bearing y
  /// tilt en 0) y reencuadra origen+destino — mismo criterio que
  /// `viaje_cliente_screen.dart._restablecerOrientacionMapa`.
  void _restablecerOrientacion() {
    _pausarSeguimiento();
    _bearingNotifier.value = 0;
    unawaited(_fitBounds());
  }

  @override
  void dispose() {
    // El controller NO se dispone a mano: `GoogleMapState.dispose()` del
    // plugin ya lo hace cuando el `GoogleMap` se desmonta.
    _controller = null;
    _siguiendo.dispose();
    _bearingNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Selector<
      ConfirmTripViewModel,
      ({
        LocationModel origen,
        LocationModel destino,
        Set<Polyline> polylines,
        bool isLoadingRoute,
        VehicleType tipoVehiculo,
      })
    >(
      selector: (context, vm) => (
        origen: vm.origin,
        destino: vm.destination,
        polylines: vm.polylines,
        isLoadingRoute: vm.isLoadingRoute,
        tipoVehiculo: vm.vehicle,
      ),
      builder: (context, data, _) {
        // Ruta nueva (al abrir o tras cambiar recogida/destino): retoma el
        // seguimiento y gira hacia el destino una sola vez. También si el
        // trazado falló: igual hay que orientar hacia el destino.
        final terminoDeCargar =
            _rutaCargandoAntes == true && !data.isLoadingRoute;
        _rutaCargandoAntes = data.isLoadingRoute;
        if (terminoDeCargar && _vistaLista) {
          _siguiendo.value = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => _aplicarRumbo());
        }
        final origen = data.origen.position;
        final destino = data.destino.position;
        final origenIcon =
            (data.tipoVehiculo == VehicleType.moto ? _motoIcon : _carIcon) ??
            BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);

        return Container(
          decoration: BoxDecoration(
            border: Border.all(color: context.palette.textPrimary, width: 1.5),
            borderRadius: BorderRadius.circular(14.r),
            boxShadow: const [
              BoxShadow(
                color: Colors.black12,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12.r),
            child: Stack(
              children: [
                // Arrastrar/rotar con el dedo suelta el seguimiento de la
                // brújula (si no, la cámara le "pelearía" el gesto). Un
                // toque corto (abrir info del marcador) no cuenta.
                Listener(
                  onPointerDown: (e) => _inicioToque = e.position,
                  onPointerMove: (e) {
                    final inicio = _inicioToque;
                    if (inicio != null && (e.position - inicio).distance > 12) {
                      _pausarSeguimiento();
                    }
                  },
                  onPointerUp: (_) => _inicioToque = null,
                  child: Mapagoogle(
                    initialTarget: LatLng(
                      (origen.latitude + destino.latitude) / 2,
                      (origen.longitude + destino.longitude) / 2,
                    ),
                    initialZoom: 13,
                    // Marcador propio de vehículo en vez del punto azul nativo
                    // de "Mi ubicación": `origen` puede diferir del GPS real
                    // (el cliente lo ajusta manualmente), así que el punto
                    // nativo podía mostrar una posición distinta a la que
                    // realmente se usa en la solicitud.
                    myLocationEnabled: false,
                    onMapCreated: _onMapCreated,
                    onCameraMove: (position) {
                      _bearingNotifier.value = position.bearing;
                    },
                    markers: {
                      // Id distinto por vehículo y posición: en iOS cambiar
                      // solo el ícono o la posición de un marcador con el
                      // mismo id a veces no se repintaba. Antes se forzaba
                      // remontando el mapa entero, lo que reiniciaba la
                      // cámara a mitad del giro.
                      Marker(
                        markerId: MarkerId(
                          'origen_${data.tipoVehiculo.firestoreKey}_'
                          '${origen.latitude},${origen.longitude}',
                        ),
                        position: origen,
                        anchor: const Offset(0.5, 0.5),
                        infoWindow: InfoWindow(
                          title: data.origen.title ?? 'Tu ubicación',
                          snippet: data.origen.subtitle,
                        ),
                        icon: origenIcon,
                      ),
                      Marker(
                        markerId: MarkerId(
                          'destino_${destino.latitude},${destino.longitude}',
                        ),
                        position: destino,
                        infoWindow: InfoWindow(
                          title: data.destino.title ?? 'Destino',
                          snippet: data.destino.subtitle,
                        ),
                        icon:
                            _destIcon ??
                            BitmapDescriptor.defaultMarkerWithHue(
                              BitmapDescriptor.hueRed,
                            ),
                      ),
                    },
                    polylines: data.polylines,
                  ),
                ),
                if (data.isLoadingRoute)
                  Positioned.fill(
                    child: Container(
                      color: context.palette.background.withValues(alpha: 0.7),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(
                              color: AppColores.primary,
                            ),
                            SizedBox(height: 12.h),
                            Text(
                              'Cargando ruta...',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16.sp,
                                color: context.palette.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  left: 10,
                  right: 10,
                  top: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AvisoDisponibilidadEnVivo(
                        lat: origen.latitude,
                        lng: origen.longitude,
                        esMoto: data.tipoVehiculo == VehicleType.moto,
                        sobreMapa: true,
                        onCambiarVehiculo: (moto) =>
                            context.read<ConfirmTripViewModel>().setVehicle(
                              moto ? VehicleType.moto : VehicleType.carro,
                            ),
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable: _siguiendo,
                        builder: (context, siguiendo, _) => AnimatedOpacity(
                          opacity: siguiendo ? 1 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: const Padding(
                            padding: EdgeInsets.only(top: 8),
                            child: _ChipOrientacion(
                              texto: 'Orientado hacia tu destino',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  right: 10.w,
                  bottom: 62.h,
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _siguiendo,
                    builder: (context, siguiendo, _) {
                      if (siguiendo) return const SizedBox.shrink();
                      return FloatingActionButton(
                        heroTag: 'orientarMapaRuta',
                        mini: true,
                        tooltip: 'Orientar hacia el destino',
                        backgroundColor: controlColors(context).primary,
                        foregroundColor: AppColores.primary,
                        onPressed: _reanudarSeguimiento,
                        child: const Icon(Icons.navigation_rounded),
                      );
                    },
                  ),
                ),
                Positioned(
                  right: 10.w,
                  bottom: 10.h,
                  child: ValueListenableBuilder<double>(
                    valueListenable: _bearingNotifier,
                    builder: (context, bearing, _) {
                      if (bearing.abs() < 0.5) return const SizedBox.shrink();
                      return FloatingActionButton(
                        heroTag: 'brujulaMapaRuta',
                        mini: true,
                        tooltip: 'Norte arriba',
                        backgroundColor: context.palette.surface,
                        foregroundColor: context.palette.textPrimary,
                        onPressed: _restablecerOrientacion,
                        child: Transform.rotate(
                          // Igual que en `viaje_cliente_screen.dart`: la
                          // aguja gira al revés de la rotación del mapa para
                          // seguir señalando el norte real.
                          angle: -bearing * math.pi / 180,
                          child: const Icon(Icons.explore),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ChipOrientacion extends StatelessWidget {
  const _ChipOrientacion({required this.texto});

  final String texto;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(99),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.explore_rounded, size: 15, color: palette.textPrimary),
          const SizedBox(width: 6),
          Text(
            texto,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
