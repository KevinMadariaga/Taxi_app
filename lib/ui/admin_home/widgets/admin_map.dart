import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/driver_home/widgets/price_tag_icon.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart'
    show ocanaCenter;

/// La ciudad ahora: conductores conectados, los que van en un viaje y los
/// clientes que nadie ha aceptado.
class AdminMap extends StatefulWidget {
  const AdminMap({
    super.key,
    required this.drivers,
    required this.trips,
    required this.waiting,
    required this.now,
    required this.padding,
    required this.onDriverTap,
    required this.onWaitingTap,
  });

  final List<ConnectedDriver> drivers;
  final List<LiveTrip> trips;
  final List<LiveTrip> waiting;
  final DateTime now;

  /// Lo que tapan la tarjeta de arriba y la hoja.
  final EdgeInsets padding;
  final ValueChanged<String> onDriverTap;
  final VoidCallback onWaitingTap;

  @override
  State<AdminMap> createState() => _AdminMapState();
}

class _AdminMapState extends State<AdminMap> {
  BitmapDescriptor? _car;
  BitmapDescriptor? _moto;
  bool _loading = false;

  /// Por texto: cambia cada minuto que pasa.
  final _waitingIcons = <String, BitmapDescriptor?>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadVehicles();
    _loadWaiting();
  }

  @override
  void didUpdateWidget(AdminMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadWaiting();
  }

  Future<void> _loadVehicles() async {
    if (_loading) return;
    _loading = true;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final icons = await Future.wait([
      for (final name in ['icon_mapa', 'icon_mapa_moto'])
        MarkerIconHelper.fromAsset(
          'assets/img/$name.png',
          size: const Size(38, 38),
          devicePixelRatio: dpr,
        ),
    ]);
    if (!mounted) return;
    setState(() {
      _car = icons.first;
      _moto = icons.last;
    });
  }

  String _label(LiveTrip trip) =>
      'Busca hace ${trip.searchingFor(widget.now).inMinutes} min';

  void _loadWaiting() {
    final labels = {for (final trip in widget.waiting) _label(trip)};
    _waitingIcons.removeWhere((label, _) => !labels.contains(label));
    final dpr = MediaQuery.devicePixelRatioOf(context);
    for (final label in labels) {
      if (_waitingIcons.containsKey(label)) continue;
      _waitingIcons[label] = null;
      // El mismo rojo en claro y en oscuro: se lee sobre los dos mapas.
      priceTagIcon(
        label,
        background: AppColores.danger,
        foreground: Colors.white,
        stem: AppColores.danger,
        devicePixelRatio: dpr,
      ).then((icon) {
        if (mounted && _waitingIcons.containsKey(label)) {
          setState(() => _waitingIcons[label] = icon);
        }
      });
    }
  }

  Marker _vehicle(String id, LatLng position, {required bool isMoto}) => Marker(
    markerId: MarkerId('conductor_$id'),
    position: position,
    anchor: const Offset(0.5, 0.5),
    consumeTapEvents: true,
    onTap: () => widget.onDriverTap(id),
    icon: (isMoto ? _moto : _car)!,
  );

  Set<Marker> get _markers => {
    if (_car != null && _moto != null) ...{
      for (final driver in widget.drivers)
        _vehicle(driver.id, driver.position.latLng, isMoto: driver.isMoto),
      for (final trip in widget.trips)
        if (trip.position case final position?
            when trip.trip.driver.id.isNotEmpty)
          _vehicle(
            trip.trip.driver.id,
            position.latLng,
            isMoto: trip.trip.isMoto,
          ),
    },
    for (final trip in widget.waiting)
      if ((trip.position, _waitingIcons[_label(trip)]) case (
        final position?,
        final icon?,
      ))
        Marker(
          markerId: MarkerId('busca_${trip.trip.id}'),
          position: position.latLng,
          anchor: const Offset(0.5, 1),
          zIndexInt: 1,
          consumeTapEvents: true,
          onTap: widget.onWaitingTap,
          icon: icon,
        ),
  };

  @override
  Widget build(BuildContext context) => GoogleMap(
    initialCameraPosition: CameraPosition(target: ocanaCenter.latLng, zoom: 13),
    padding: widget.padding,
    style: Theme.of(context).brightness == Brightness.dark
        ? MapStyle.googleMapJson
        : null,
    markers: _markers,
    rotateGesturesEnabled: false,
    tiltGesturesEnabled: false,
    compassEnabled: false,
    mapToolbarEnabled: false,
    myLocationButtonEnabled: false,
    zoomControlsEnabled: false,
  );
}
