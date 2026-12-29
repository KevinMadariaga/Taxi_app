import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:provider/provider.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/promotion_listener.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/paso_tour.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/tour_introductorio.dart'
    show mostrarTourIntroductorio;
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/ui/account/widgets/account_screen.dart';
import 'package:taxi_app/ui/client_home/view_models/client_home_view_model.dart';
import 'package:taxi_app/ui/core/widgets/hint_balloon.dart';
import 'package:taxi_app/ui/core/widgets/pending_rating_dialog.dart';
import 'package:taxi_app/ui/client_trip/widgets/client_trip_screen.dart';
import 'package:taxi_app/ui/trip_history/widgets/trip_history_screen.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/confirmar_dialog.dart';

import 'package:taxi_app/ui/core/widgets/ads_carousel.dart';
import 'advertise_business.dart';
import 'client_home_navigation.dart';
import 'destination_search_box.dart';
import 'favorites_section.dart';
import 'for_you_section.dart';
import 'home_bottom_nav_bar.dart';
import 'home_header.dart';
import 'identity_note.dart';
import 'pending_trip_banner.dart';
import 'services_tab.dart';
import 'welcome_dialog.dart';

/// Inicio del cliente con cuatro pestañas: Inicio (búsqueda, favoritos,
/// último destino, promoción de negocios, "Elige tu vehículo" y anuncios), Servicios, Actividad
/// (historial de viajes) y Cuenta (perfil, ayuda y seguridad).
class ClientHomeScreen extends StatelessWidget {
  const ClientHomeScreen({super.key, this.authUid});

  /// Uid recibido tras el login, por si Firebase Auth aún no lo expone.
  final String? authUid;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (c) => ClientHomeViewModel(
        auth: c.read(),
        users: c.read(),
        session: c.read(),
        location: c.read(),
        favorites: c.read(),
        externalApps: c.read(),
        trips: c.read(),
        requests: c.read(),
        support: c.read(),
        status: c.read(),
        identity: c.read(),
        initialUserId: authUid,
      )..load.execute(),
      child: const _ClientHomeView(),
    );
  }
}

class _ClientHomeView extends StatefulWidget {
  const _ClientHomeView();

  @override
  State<_ClientHomeView> createState() => _ClientHomeViewState();
}

class _ClientHomeViewState extends State<_ClientHomeView>
    with WidgetsBindingObserver {
  late final ClientHomeViewModel _vm = context.read();

  int _tab = HomeBottomNavBar.home;

  /// Pestañas ya abiertas: Actividad y Cuenta leen Firestore al crearse, así
  /// que se construyen recién la primera vez que se visitan.
  final _visitedTabs = {HomeBottomNavBar.home};

  /// Se enciende al terminar la entrada (bienvenida → recorrido →
  /// calificación pendiente): recién ahí puede salir una promoción.
  final _promotionsEnabled = ValueNotifier(false);

  bool _gpsPromptShown = false;
  bool _requestingPermissions = false;
  Route<dynamic>? _gpsDialog;

  // Tras más de 3 min en segundo plano el cliente pudo moverse: al volver se
  // fuerza una ubicación nueva en vez del refresco liviano.
  DateTime? _backgroundedAt;
  static const _longBackground = Duration(minutes: 3);

  // Partes que ilumina el recorrido de la primera vez.
  final _tourLocation = GlobalKey(debugLabel: 'tour-ubicacion');
  final _tourSearch = GlobalKey(debugLabel: 'tour-buscador');
  final _tourFavorites = GlobalKey(debugLabel: 'tour-favoritos');
  final _tourAds = GlobalKey(debugLabel: 'tour-publicidad');
  final _tourForYou = GlobalKey(debugLabel: 'tour-para-ti');
  final _tourMenu = GlobalKey(debugLabel: 'tour-menu');

  // Globo de la recogida: se ancla bajo la dirección del encabezado.
  final _pickupLink = LayerLink();
  String? _pickupHint;
  bool _pickupHintChecked = false;
  bool _welcomeDone = false;
  // Mientras se pregunta si toca el globo: la nota de identidad espera.
  bool _checkingPickupHint = false;
  Timer? _pickupHintTimer;
  static const _pickupHintDuration = Duration(seconds: 8);

  // Globo "Valida tu identidad", hacia la pestaña Cuenta.
  bool _identityHint = false;
  bool _identityHintChecked = false;
  bool _revealIdentity = false;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_maybeShowPickupHint);
    _vm.addListener(_maybeShowIdentityHint);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // En cadena, no en paralelo: GPS, permiso, bienvenida y calificación
      // pueden abrir algo encima del inicio y no deben apilarse. La
      // promoción va al final de todo.
      _startLocation()
          .then((_) => _maybeShowWelcome())
          .then((_) {
            if (mounted) setState(() => _welcomeDone = true);
            _maybeShowPickupHint();
            _maybeShowIdentityHint();
            return _maybeShowPendingRating();
          })
          .whenComplete(() {
            if (mounted) _promotionsEnabled.value = true;
          });
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_maybeShowPickupHint);
    _vm.removeListener(_maybeShowIdentityHint);
    _pickupHintTimer?.cancel();
    _promotionsEnabled.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _backgroundedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final since = _backgroundedAt;
      // Solo al volver de segundo plano: `resumed` también llega tras un
      // `inactive` corto (diálogos del sistema, cortina de notificaciones,
      // cambio de foco) y pedía el GPS otra vez sin motivo.
      if (since == null) return;
      _backgroundedAt = null;
      _pickupHintChecked = false;
      _onResumed(
        longBackground: DateTime.now().difference(since) >= _longBackground,
      );
    }
  }

  // ── Barra de estado ──────────────────────────────────────────────────────

  /// Con `AnnotatedRegion` Flutter la vuelve a aplicar sola al regresar de
  /// otra pantalla (con `SystemChrome` quedaba el color de la anterior).
  SystemUiOverlayStyle get _statusBarStyle {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: _tabBackground,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
    );
  }

  /// Actividad y Cuenta usan el fondo de sus pantallas; Inicio y Servicios,
  /// el de superficie.
  Color get _tabBackground =>
      _tab == HomeBottomNavBar.activity || _tab == HomeBottomNavBar.account
      ? context.palette.background
      : context.palette.surface;

  // ── Entrada: bienvenida, recorrido, calificación pendiente ───────────────

  /// Solo la primera vez en este teléfono. El recorrido sale únicamente si
  /// el cliente pide ayuda.
  Future<void> _maybeShowWelcome() async {
    if (!await _vm.shouldShowWelcome() || !mounted) return;
    final wantsHelp = await showWelcomeDialog(context);
    if (wantsHelp && mounted) await _showTour();
  }

  Future<void> _showTour() async {
    if (_tab != HomeBottomNavBar.home) return;
    // Que termine de cerrarse la bienvenida antes de medir.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;
    await mostrarTourIntroductorio(context, [
      PasoTour(
        objetivo: _tourLocation,
        icono: Icons.my_location_rounded,
        titulo: 'Tu ubicación',
        descripcion:
            'Es tu punto de recogida. Tócalo para buscar otro lugar, '
            'elegir un favorito o marcarlo en el mapa.',
      ),

      PasoTour(
        objetivo: _tourSearch,
        icono: Icons.search_rounded,
        titulo: '¿A dónde vamos?',
        descripcion:
            'Toca aquí para escribir tu destino o elegirlo en el mapa. '
            'Luego confirmas el punto de recogida, el vehículo y tu oferta.',
      ),
      if (_vm.favorites.isNotEmpty)
        PasoTour(
          objetivo: _tourFavorites,
          icono: Icons.star_rounded,
          titulo: 'Tus lugares',
          descripcion:
              'Guarda tus sitios frecuentes, como casa o trabajo, y pide un '
              'viaje con un solo toque.',
        ),
      PasoTour(
        objetivo: _tourAds,
        icono: Icons.campaign_rounded,
        titulo: 'Tu negocio en Ride',
        descripcion:
            'Aquí rotan los anuncios. ¿Tienes un negocio? Toca "¿Quieres '
            'promocionar tu negocio?" y escríbenos.',
      ),
      PasoTour(
        objetivo: _tourForYou,
        icono: Icons.two_wheeler_rounded,
        titulo: 'Elige tu vehículo',
        descripcion:
            'Elige carro o moto y luego tu destino: el vehículo ya queda '
            'marcado cuando confirmas el viaje.',
      ),
      PasoTour(
        objetivo: _tourMenu,
        icono: Icons.menu_rounded,
        titulo: 'Menú',
        descripcion:
            'En "Servicios" ves los vehículos y precios, en "Actividad" tus '
            'viajes y en "Cuenta" tus datos, la ayuda y la seguridad.',
        margen: 2,
        radio: 12,
      ),
    ]);
  }

  Future<void> _maybeShowPendingRating() async {
    final tripId = await _vm.unratedTripId();
    if (tripId == null || !mounted) return;
    await showPendingRatingDialog(
      context,
      asDriver: false,
      onRate: () => Navigator.of(context).pushNamed(
        RutasApp.resumenCliente,
        arguments: {'solicitudId': tripId, 'pendiente': true},
      ),
    );
  }

  // ── Viajes andando ───────────────────────────────────────────────────────

  void _openTrip(String tripId) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          ClientTripScreen(tripId: tripId, currentUserId: _vm.clientId ?? ''),
    ),
  );

  void _openTripSearch(String tripId) => Navigator.of(
    context,
  ).pushNamed(RutasApp.buscandoTaxi, arguments: {'solicitudId': tripId});

  Future<void> _cancelPendingTrip(PendingTrip trip) async {
    final scheduled = trip.kind == PendingTripKind.scheduled;
    final confirmed = await mostrarConfirmacion(
      context,
      titulo: scheduled ? 'Cancelar viaje programado' : 'Cancelar búsqueda',
      mensaje: scheduled
          ? 'Ya no buscaremos conductor para este viaje.'
          : 'Dejaremos de buscar conductor para este viaje.',
      accion: 'Cancelar viaje',
      cancelar: 'Volver',
      peligro: true,
    );
    if (!confirmed) return;
    await _vm.cancelPendingTrip.execute(trip.id);
    if (_vm.cancelPendingTrip.result case Error(:final error)) {
      _snack('$error');
    }
  }

  // ── Ubicación y GPS ──────────────────────────────────────────────────────

  /// De vez en cuando (una vez al día) recuerda que la recogida se puede
  /// cambiar. Espera a que se cierre la bienvenida y a tener la dirección.
  Future<void> _maybeShowPickupHint() async {
    if (!mounted ||
        _pickupHintChecked ||
        !_welcomeDone ||
        !_vm.canShowPickupHint ||
        _tab != HomeBottomNavBar.home ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _pickupHintChecked = true;
    setState(() => _checkingPickupHint = true);
    final updated = _vm.locationWasUpdated;
    final show = await _vm.shouldShowPickupHint();
    if (!mounted) return;
    setState(() {
      _checkingPickupHint = false;
      if (show) {
        _pickupHint =
            '${updated ? 'Actualizamos tu ubicación. ' : ''}'
            'Te recogeremos aquí. Si no es el lugar, toca la dirección para '
            'cambiarla.';
      }
    });
    if (!show) return _maybeShowIdentityHint();
    _pickupHintTimer = Timer(_pickupHintDuration, _hidePickupHint);
  }

  void _hidePickupHint() {
    _pickupHintTimer?.cancel();
    if (!mounted || _pickupHint == null) return;
    setState(() => _pickupHint = null);
    _maybeShowIdentityHint();
  }

  /// La primera vez, sin validar: después de la bienvenida y del globo de la
  /// recogida, para que no salgan dos a la vez.
  Future<void> _maybeShowIdentityHint() async {
    if (!mounted ||
        _identityHintChecked ||
        !_welcomeDone ||
        _checkingPickupHint ||
        _pickupHint != null ||
        _vm.identityState != IdentityState.unverified ||
        _tab != HomeBottomNavBar.home ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _identityHintChecked = true;
    final show = await _vm.shouldShowIdentityHint();
    // Mientras se consultaba pudo ir a Cuenta: allá ya ve el cuadro.
    if (show && mounted && _tab == HomeBottomNavBar.home) {
      setState(() => _identityHint = true);
    }
  }

  void _hideIdentityHint() => setState(() => _identityHint = false);

  /// La dirección del encabezado: elegir otro punto de recogida o
  /// volver al GPS.
  Future<void> _changePickup() async {
    _hidePickupHint();
    FocusScope.of(context).unfocus();
    // El GPS, no el punto elegido: si no, "Ubicación actual" era ese punto.
    final choice = await ClientHomeNavigation.toPickupLocation(
      context,
      _vm.gpsLocation,
    );
    if (choice == null || !mounted) return;
    if (choice.isCurrentLocation) {
      _vm.followGps();
      // Vuelve al GPS: pide permiso si falta y trae la posición nueva.
      if (await _ensureGpsAndPermission()) await _refreshLocation(force: true);
      return;
    }
    if (choice.position case final p?) {
      _vm.setManualPickup(p, name: choice.name);
    }
  }

  /// Solo espera los diálogos; la posición llega después, sin frenar la
  /// bienvenida.
  Future<void> _startLocation() async {
    if (await _ensureGpsAndPermission()) unawaited(_refreshLocation());
  }

  Future<void> _refreshLocation({bool force = false}) async {
    await (force ? _vm.forceRefreshLocation : _vm.refreshLocation).execute();
  }

  Future<bool> _ensureGpsAndPermission() async {
    if (!mounted || _requestingPermissions) return false;
    _requestingPermissions = true;
    try {
      if (!await _ensureGpsOn()) return false;
      if (!await _vm.hasLocationPermission()) {
        if (!mounted) return false;
        final ask = await mostrarConfirmacion(
          context,
          titulo: 'Permiso de ubicación',
          mensaje:
              'Necesitamos permiso de ubicación para mostrar tu posición en '
              'el mapa.',
          accion: 'Permitir',
          icono: Icons.my_location_rounded,
        );
        if (!ask) return false;
        if (!await _vm.requestLocationPermission()) {
          _snack('Permiso de ubicación no concedido.');
          return false;
        }
      }
      return true;
    } finally {
      _requestingPermissions = false;
    }
  }

  /// `true` si el GPS está encendido (o el cliente lo encendió desde ajustes).
  Future<bool> _ensureGpsOn() async {
    if (await _vm.isLocationServiceEnabled()) {
      _gpsPromptShown = false;
      return true;
    }
    if (!mounted) return false;
    final asking = mostrarConfirmacion(
      context,
      titulo: 'GPS desactivado',
      mensaje: 'Activa el GPS para que la app pueda obtener tu ubicación.',
      accion: 'Activar',
      icono: Icons.location_off_rounded,
    );
    // El diálogo ya está arriba (se abre sin esperar): se guarda su ruta para
    // cerrar ese y no otro que haya encima.
    Navigator.of(context).popUntil((route) {
      _gpsDialog = route;
      return true;
    });
    final open = await asking;
    _gpsDialog = null;
    if (open) {
      await _vm.openLocationSettings();
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (await _vm.isLocationServiceEnabled()) {
        _gpsPromptShown = false;
        return true;
      }
    }
    _gpsPromptShown = true;
    _snack('GPS no está activo. Actívalo para continuar.');
    return false;
  }

  Future<void> _onResumed({bool longBackground = false}) async {
    if (!mounted) return;
    // El diálogo de GPS quedó abierto y el cliente volvió de ajustes.
    if (_gpsDialog case final dialog? when dialog.isActive) {
      Navigator.of(context).removeRoute(dialog);
      _gpsDialog = null;
    }
    if (_gpsPromptShown && !await _vm.isLocationServiceEnabled()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('El GPS sigue desactivado.'),
          action: SnackBarAction(label: 'Reintentar', onPressed: _onResumed),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (await _ensureGpsAndPermission()) {
      await _refreshLocation(force: longBackground);
    }
  }

  // ── Acciones ─────────────────────────────────────────────────────────────

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  LatLng _latLng(Coordinates c) => LatLng(c.latitude, c.longitude);

  Future<void> _onFavoriteTap(FavoritePlace place) async {
    final destination = place.position;
    if (destination == null) {
      _snack('Ubicación no disponible');
      return;
    }
    await _requestTripTo(
      name: place.name.isNotEmpty ? place.name : place.address,
      address: place.address,
      destination: destination,
    );
  }

  /// Del inicio directo a confirmar viaje, con la ubicación actual como
  /// recogida.
  Future<void> _requestTripTo({
    required String name,
    required String address,
    required Coordinates destination,
  }) async {
    // Sin GPS no hay punto de recogida: usar el destino creaba un viaje con
    // recogida == destino. Se va al flujo normal, que lo pide en el mapa.
    final origin = _vm.currentLocation;
    if (origin == null) {
      await _openDestinationSearch();
      return;
    }
    // Ya resuelta en segundo plano; solo si aún no llegó se espera aquí.
    final originAddress = await _vm.pickupAddressFor(origin);
    if (!mounted) return;
    FocusScope.of(context).unfocus();
    await ClientHomeNavigation.toConfirmTrip(
      context,
      origin: LocationModel(
        position: _latLng(origin),
        title: originAddress,
        subtitle: originAddress,
      ),
      destination: LocationModel(
        position: _latLng(destination),
        title: name,
        subtitle: address,
      ),
    );
  }

  bool _navigating = false;

  /// [vehicle] viene de "Elige tu vehículo"; `null` desde "¿A dónde vamos?"
  /// (el vehículo se elige en el detalle).
  Future<void> _openDestinationSearch({VehicleType? vehicle}) async {
    // Doble toque rápido: no abrir la búsqueda dos veces.
    if (_navigating) return;
    _navigating = true;
    FocusScope.of(context).unfocus();
    // Sin esperar al geocoding: la dirección de recogida solo hace falta al
    // elegir el destino, y para entonces ya suele estar resuelta.
    await ClientHomeNavigation.toDestinationSearch(
      context,
      () => _vm.currentLocation,
      originAddress: _vm.pickupAddressFor,
      vehicle: vehicle,
    );
    _navigating = false;
    // Desde la búsqueda se pueden crear o borrar favoritos.
    if (mounted) {
      unawaited(_vm.loadFavorites.execute());
    }
  }

  Future<void> _onRemoveFavorite(FavoritePlace place) async {
    final ok = await mostrarConfirmacion(
      context,
      titulo: 'Eliminar favorito',
      mensaje: '¿Eliminar "${place.name}" de tus favoritos?',
      accion: 'Eliminar',
      peligro: true,
    );
    if (!ok) return;
    await _vm.removeFavorite.execute(place.id);
    if (_vm.removeFavorite.result is Error) _snack('No se pudo eliminar.');
  }

  void _onTabTap(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      _tab = index;
      _visitedTabs.add(index);
      if (index == HomeBottomNavBar.account) _identityHint = false;
    });
  }

  Future<void> _showAdvertising() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.sheetBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheet) => AdvertiseBusinessSheet(
        onContact: () async {
          Navigator.of(sheet).pop();
          final opened = await _vm.contactAdvertising(
            advertisingWhatsAppMessage,
          );
          if (!opened) _snack('No se pudo abrir WhatsApp');
        },
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────────────────────

  static const _maxContentWidth = 640.0;

  /// Las pestañas no visitadas no se construyen (ver [_visitedTabs]).
  Widget _lazyTab(int index, Widget Function() build) =>
      _visitedTabs.contains(index) ? build() : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final isTablet = MediaQuery.sizeOf(context).width >= 600;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _statusBarStyle,
      child: PopScope(
        // Atrás en otra pestaña vuelve a Inicio; en Inicio no sale de la app.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _tab != HomeBottomNavBar.home) {
            _onTabTap(HomeBottomNavBar.home);
          }
        },
        child: Scaffold(
          backgroundColor: _tabBackground,
          // La barra flota sobre el contenido: el body sigue por detrás y
          // recibe en `MediaQuery.padding.bottom` el alto de la barra.
          extendBody: true,
          body: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                IndexedStack(
                  index: _tab,
                  children: [
                    _buildHomeTab(isTablet),
                    _lazyTab(
                      HomeBottomNavBar.services,
                      () => ServicesTab(
                        onSelect: (v) => _openDestinationSearch(vehicle: v),
                      ),
                    ),
                    _lazyTab(
                      HomeBottomNavBar.activity,
                      () => const TripHistoryScreen(asDriver: false),
                    ),
                    _lazyTab(
                      HomeBottomNavBar.account,
                      () => AccountScreen(
                        isDriver: false,
                        revealIdentity: _revealIdentity,
                      ),
                    ),
                  ],
                ),
                if (_identityHint &&
                    _tab == HomeBottomNavBar.home &&
                    _pickupHint == null &&
                    !_checkingPickupHint)
                  _identityBalloon(),
                PromotionListener(
                  audience: PromotionAudience.clients,
                  enabled: _promotionsEnabled,
                ),
              ],
            ),
          ),
          bottomNavigationBar: KeyedSubtree(
            key: _tourMenu,
            child: HomeBottomNavBar(selectedIndex: _tab, onTap: _onTabTap),
          ),
        ),
      ),
    );
  }

  /// Encima de la barra y de su mismo ancho, con la punta en "Cuenta".
  Widget _identityBalloon() => Builder(
    builder: (context) => Positioned(
      left: 0,
      right: 0,
      // Alto de la barra flotante (extendBody) + la punta.
      bottom: MediaQuery.paddingOf(context).bottom + 12,
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Selector<ClientHomeViewModel, (IdentityState?, bool)>(
              selector: (_, vm) => (vm.identityState, vm.identityRequired),
              builder: (_, data, _) => data.$1 != IdentityState.unverified
                  ? const SizedBox.shrink()
                  : HintBalloon(
                      towardsLastTab: true,
                      message:
                          'Valida tu identidad: '
                          '${data.$2 ? 'la necesitas' : 'pronto la necesitarás'}'
                          ' para pedir viajes. Toca aquí para ir a tu cuenta.',
                      onTap: () {
                        _revealIdentity = true;
                        _onTabTap(HomeBottomNavBar.account);
                      },
                      onClose: _hideIdentityHint,
                    ),
            ),
          ),
        ),
      ),
    ),
  );

  /// Separación única entre secciones del inicio: mismo ritmo en todas.
  static const sectionGap = 26.0;

  Widget _buildHomeTab(bool isTablet) {
    final carouselHeight = (MediaQuery.sizeOf(context).height * 0.24).clamp(
      // El cuadro "¿Quieres promocionar?" mide unos 200.
      210.0,
      230.0,
    );
    // Centrado con ancho máximo: en tablet no se estira de borde a borde.
    // `topCenter` y no `Center`: con poco contenido, `Center` lo centraba
    // también en vertical y dejaba un hueco bajo la barra de estado.
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        // Pocos elementos: todos construidos para que el recorrido los
        // encuentre aunque estén más abajo.
        child: SingleChildScrollView(
          // Poco aire arriba: separado de la barra de estado sin hueco.
          padding: EdgeInsets.fromLTRB(
            isTablet ? 32 : 20,
            8,
            isTablet ? 32 : 20,
            // Alto de la barra flotante (extendBody) + aire.
            MediaQuery.paddingOf(context).bottom + 24,
          ),
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Selector<
                    ClientHomeViewModel,
                    (String, bool, bool, String?, String?)
                  >(
                    selector: (_, vm) => (
                      vm.clientName,
                      vm.currentLocation != null,
                      vm.isLocating,
                      vm.manualPickupName,
                      vm.pickupAddress,
                    ),
                    builder: (_, data, _) => HomeHeader(
                      locationLink: _pickupLink,
                      address: data.$5,
                      locationKey: _tourLocation,
                      clientName: data.$1,
                      hasLocation: data.$2,
                      isLocating: data.$3,
                      pickupName: data.$4,
                      onLocationTap: _changePickup,
                      isTablet: isTablet,
                    ),
                  ),
                  const SizedBox(height: 22),
                  KeyedSubtree(
                    key: _tourSearch,
                    child: DestinationSearchBox(
                      isTablet: isTablet,
                      onTap: _openDestinationSearch,
                    ),
                  ),
                  // En revisión, por corregir o bloqueada: no se cierra; nunca a la
                  // vez que el globo de la recogida (004 RF-37, D-36).
                  if (_welcomeDone &&
                      _pickupHint == null &&
                      !_checkingPickupHint)
                    Selector<ClientHomeViewModel, (IdentityState?, bool)>(
                      selector: (_, vm) =>
                          (vm.identityState, vm.identityRequired),
                      builder: (_, data, _) => switch (data.$1) {
                        final state?
                            when state != IdentityState.verified &&
                                state != IdentityState.unverified =>
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: IdentityNote(
                              state: state,
                              required: data.$2,
                              onValidate: () => Navigator.of(
                                context,
                              ).pushNamed(RutasApp.validarIdentidad),
                              onSupport: () => Navigator.of(context).pushNamed(
                                RutasApp.soporteChat,
                                arguments: {'userType': 'cliente'},
                              ),
                            ),
                          ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  // Viaje programado o búsqueda con "Avísame".
                  Selector<ClientHomeViewModel, List<PendingTrip>>(
                    selector: (_, vm) => vm.pendingTrips,
                    builder: (_, trips, _) => PendingTripBanner(
                      trips: trips,
                      onDriverFound: _openTrip,
                      onView: _openTripSearch,
                      onCancel: _cancelPendingTrip,
                    ),
                  ),
                  KeyedSubtree(
                    key: _tourFavorites,
                    child:
                        Selector<
                          ClientHomeViewModel,
                          (List<FavoritePlace>, bool)
                        >(
                          selector: (_, vm) =>
                              (vm.favorites, vm.isLoadingFavorites),
                          builder: (_, data, _) => FavoritesSection(
                            isTablet: isTablet,
                            favorites: data.$1,
                            isLoading: data.$2,
                            onFavoriteTap: _onFavoriteTap,
                            onRemove: _onRemoveFavorite,
                          ),
                        ),
                  ),
                  const SizedBox(height: sectionGap),
                  KeyedSubtree(
                    key: _tourAds,
                    child: AdsCarousel(
                      height: carouselHeight,
                      lastCard: AdvertiseBusinessCard(onTap: _showAdvertising),
                    ),
                  ),
                  // El título de la sección ya trae 6 de aire (zona táctil).
                  const SizedBox(height: sectionGap - 6),
                  KeyedSubtree(
                    key: _tourForYou,
                    child: ForYouSection(
                      onSelect: (v) => _openDestinationSearch(vehicle: v),
                      onSeeAll: () => _onTabTap(HomeBottomNavBar.services),
                    ),
                  ),
                ],
              ),
              // Flota sobre el contenido: aparece sin mover la pantalla y se
              // desplaza con ella.
              if (_pickupHint case final hint?)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: CompositedTransformFollower(
                    link: _pickupLink,
                    targetAnchor: Alignment.bottomLeft,
                    offset: const Offset(0, 10),
                    child: HintBalloon(message: hint, onClose: _hidePickupHint),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
