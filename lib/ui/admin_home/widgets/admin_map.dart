import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/map_style.dart';
import 'package:taxi_app/core/utils/marker_icon_helper.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/core/widgets/party_avatar.dart';
import 'package:taxi_app/ui/driver_home/widgets/price_tag_icon.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart'
    show ocanaCenter;

/// La ciudad ahora: conductores conectados, los que van en un viaje y las
/// solicitudes, con la foto del cliente y el valor.
class AdminMap extends StatefulWidget {
  const AdminMap({
    super.key,
    required this.drivers,
    required this.trips,
    required this.requests,
    required this.now,
    required this.padding,
    required this.onDriverTap,
    required this.onRequestTap,
  });

  final List<ConnectedDriver> drivers;
  final List<LiveTrip> trips;
  final List<LiveTrip> requests;
  final DateTime now;

  /// Lo que tapan la tarjeta de arriba y la hoja.
  final EdgeInsets padding;
  final ValueChanged<String> onDriverTap;
  final ValueChanged<String> onRequestTap;

  @override
  State<AdminMap> createState() => _AdminMapState();
}

typedef _Tag = ({
  String photo,
  String initials,
  String label,
  bool isLate,
  bool isDark,
});

class _AdminMapState extends State<AdminMap> {
  BitmapDescriptor? _car;
  BitmapDescriptor? _moto;
  bool _loading = false;

  /// Por lo que muestran: cambia al subir la oferta o al hacerse tarde.
  final _tags = <_Tag, BitmapDescriptor?>{};
  final _photos = <String, Future<ui.Image?>>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadVehicles();
    _loadTags();
  }

  @override
  void didUpdateWidget(AdminMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _loadTags();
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

  _Tag _tagOf(LiveTrip request) {
    final client = request.trip.client;
    return (
      photo: client.photoUrl,
      initials: PartyAvatar.initials(client.name),
      label: request.trip.fare > 0 ? pesos(request.trip.fare) : 'Solicitud',
      isLate: request.isWaitingTooLong(widget.now),
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
  }

  void _loadTags() {
    final tags = {for (final request in widget.requests) _tagOf(request)};
    _tags.removeWhere((tag, _) => !tags.contains(tag));
    final urls = {for (final tag in tags) tag.photo};
    _photos.removeWhere((url, _) => !urls.contains(url));
    for (final tag in tags) {
      if (_tags.containsKey(tag)) continue;
      _tags[tag] = null;
      _draw(tag);
    }
  }

  /// Primero con las iniciales: la foto puede tardar o no llegar.
  Future<void> _draw(_Tag tag) async {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // El mismo rojo en claro y en oscuro: se lee sobre los dos mapas.
    final background = tag.isLate
        ? AppColores.danger
        : tag.isDark
        ? Colors.white
        : AppColores.ink900;
    Future<void> show(ui.Image? photo) async {
      final icon = await priceTagIcon(
        tag.label,
        background: background,
        foreground: background == Colors.white
            ? AppColores.ink900
            : Colors.white,
        stem: background,
        devicePixelRatio: dpr,
        avatar: (photo: photo, initials: tag.initials),
      );
      if (mounted && _tags.containsKey(tag)) {
        setState(() => _tags[tag] = icon);
      }
    }

    await show(null);
    if (tag.photo.isEmpty || !mounted) return;
    final photo = await (_photos[tag.photo] ??= _loadPhoto(tag.photo));
    if (photo != null) await show(photo);
  }

  static Future<ui.Image?> _loadPhoto(String url) async {
    try {
      final data = await NetworkAssetBundle(Uri.parse(url)).load(url);
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 120,
      );
      return (await codec.getNextFrame()).image;
    } catch (_) {
      return null;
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
    for (final request in widget.requests)
      if ((request.position, _tags[_tagOf(request)]) case (
        final position?,
        final icon?,
      ))
        Marker(
          markerId: MarkerId('busca_${request.trip.id}'),
          position: position.latLng,
          anchor: const Offset(0.5, 1),
          zIndexInt: request.isWaitingTooLong(widget.now) ? 2 : 1,
          consumeTapEvents: true,
          onTap: () => widget.onRequestTap(request.trip.id),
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
