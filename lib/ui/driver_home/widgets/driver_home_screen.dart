import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taxi_app/ui/core/widgets/ads_carousel.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:provider/provider.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/promotion_listener.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/paso_tour.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/tour_introductorio.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_comments/widgets/driver_comments_screen.dart';
import 'package:taxi_app/ui/trip_history/widgets/trip_history_screen.dart';
import 'package:taxi_app/ui/account/widgets/account_screen.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/identity_validation/widgets/identity_status_banner.dart';
import 'package:taxi_app/ui/core/widgets/hint_balloon.dart';
import 'package:taxi_app/ui/core/widgets/pending_rating_dialog.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/ui/core/membership_text.dart';

import 'counteroffer_sheet.dart';
import 'driver_bottom_bar.dart';
import 'driver_header.dart';
import 'driver_home_dialogs.dart';
import 'driver_home_navigation.dart';
import 'driver_idle_map.dart';
import 'driver_pause_overlay.dart';
import 'driver_sheet.dart';
import 'home_entry_cover.dart';
import 'request_preview_card.dart';

/// Inicio del conductor: conectarse, ver las solicitudes cercanas y
/// aceptarlas o contraofertar.
class DriverHomeScreen extends StatelessWidget {
  const DriverHomeScreen({super.key});

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (c) => DriverHomeViewModel(
      auth: c.read(),
      users: c.read(),
      trips: c.read(),
      presence: c.read(),
      location: c.read(),
      routes: c.read(),
      alerts: c.read(),
      session: c.read(),
      penalties: c.read(),
      finishedTrips: c.read(),
      support: c.read(),
      status: c.read(),
      wallet: c.read(),
    ),
    child: const _DriverHomeView(),
  );
}

class _DriverHomeView extends StatefulWidget {
  const _DriverHomeView();

  @override
  State<_DriverHomeView> createState() => _DriverHomeViewState();
}

class _DriverHomeViewState extends State<_DriverHomeView>
    with WidgetsBindingObserver {
  late final DriverHomeViewModel _vm = context.read();
  StreamSubscription<DriverHomeEvent>? _events;

  bool _gpsPromptShown = false;

  /// La entrada (permisos, ubicación, calificar, recorrido) en curso.
  Future<void>? _entering;

  /// El aviso del GPS abierto: al volver de Ajustes se cierra ese, no el que
  /// le haya quedado encima.
  Route<dynamic>? _gpsDialog;
  bool _requestingPermissions = false;
  bool _enteringTrip = false;

  /// Cubre también la pregunta del permiso, antes de que [_vm] acepte.
  bool _accepting = false;
  bool _inBackground = false;

  final _preloadedPhotos = <String>{};

  /// Alto del inicio a la vista: con una solicitud abierta la barra de abajo
  /// se va, y el mapa oculto no debe cambiar de tamaño.
  double _homeHeight = 0;

  int _tab = DriverBottomBar.home;

  /// Las demás pestañas leen Firestore: se montan al abrirlas.
  final _visitedTabs = {DriverBottomBar.home};

  /// Se enciende al terminar la entrada (permisos → ubicación → recorrido):
  /// recién ahí puede salir una promoción.
  final _promotionsEnabled = ValueNotifier(false);

  // Partes que ilumina el recorrido de la primera vez.
  final _tourProfile = GlobalKey(debugLabel: 'tour-perfil-conductor');
  final _tourMap = GlobalKey(debugLabel: 'tour-mapa-conductor');
  final _tourConnect = GlobalKey(debugLabel: 'tour-conectar');
  final _tourMenu = GlobalKey(debugLabel: 'tour-menu-conductor');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _events = _vm.events.listen(_onEvent);
    _vm.addListener(_preloadClientPhotos);
    mandatoryUpdate.addListener(_onMandatoryUpdate);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _vm.start();
      _onMandatoryUpdate();
      _entering = _enter();
    });
  }

  void _onMandatoryUpdate() {
    if (MandatoryUpdateScreen.isOpen) _vm.suspendForUpdate();
  }

  @override
  void dispose() {
    mandatoryUpdate.removeListener(_onMandatoryUpdate);
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    _vm.removeListener(_preloadClientPhotos);
    _promotionsEnabled.dispose();
    super.dispose();
  }

  /// Para que al abrir una solicitud la foto del cliente ya esté lista.
  void _preloadClientPhotos() {
    for (final request in _vm.requests) {
      final url = request.clientPhotoUrl ?? '';
      if (url.isEmpty || !_preloadedPhotos.add(url)) continue;
      // Si falla, la solicitud la vuelve a pedir al abrirse.
      unawaited(precacheImage(clientPhoto(url), context, onError: (_, _) {}));
    }
  }

  // ── Entrada ──────────────────────────────────────────────────────────────

  Future<void> _enter() async {
    try {
      final located = await _ensureLocation(explainPermission: false);
      if (!mounted) return;
      located ? await _vm.prepareLocation() : _vm.skipLocation();
      await _vm.ready;
      await _maybeShowPendingRating();
      if (located) await _maybeShowTour();
      if (mounted) await _vm.maybeShowPaymentsHint();
    } finally {
      if (mounted) _promotionsEnabled.value = true;
    }
  }

  Future<void> _maybeShowPendingRating() async {
    final tripId = await _vm.unratedTripId();
    // Pudo entrar un viaje mientras se consultaba.
    if (tripId == null || !mounted || _enteringTrip) return;
    await showPendingRatingDialog(
      context,
      asDriver: true,
      onRate: () => Navigator.of(context).pushNamed(
        RutasApp.resumenConductor,
        arguments: {'solicitudId': tripId, 'pendiente': true},
      ),
    );
  }

  Future<void> _maybeShowTour() async {
    final uid = _vm.userId;
    if (uid == null) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    if (_tab != DriverBottomBar.home || _vm.selected != null) return;
    await mostrarTourSiEsPrimeraVez(
      context,
      tourId: 'inicio_conductor_v1',
      uid: uid,
      pasos: [
        PasoTour(
          objetivo: _tourProfile,
          icono: Icons.badge_outlined,
          titulo: 'Tu tarjeta de conductor',
          descripcion:
              'Tu nombre, tu foto y tu calificación, que es el promedio de lo '
              'que te dan los pasajeros.',
        ),
        PasoTour(
          objetivo: _tourConnect,
          icono: Icons.power_settings_new_rounded,
          titulo: 'Conéctate para recibir viajes',
          descripcion: 'Desde aquí empiezas y dejas de recibir solicitudes.',
          radio: 16,
        ),
        PasoTour(
          objetivo: _tourMap,
          icono: Icons.local_taxi_rounded,
          titulo: 'Solicitudes cercanas',
          descripcion:
              'Conectado, verás en el mapa cuánto paga cada pasajero cercano '
              'y abajo el listado. Toca una solicitud para ver el recorrido, '
              'aceptarla o proponer otro valor.',
        ),
        PasoTour(
          objetivo: _tourMenu,
          icono: Icons.menu_rounded,
          titulo: 'Menú',
          descripcion:
              'Tus viajes, los comentarios de los pasajeros y, en "Cuenta", '
              'tu perfil, tu vehículo y la ayuda.',
          margen: 2,
          radio: 12,
        ),
      ],
    );
  }

  // ── Segundo plano ────────────────────────────────────────────────────────

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _inBackground = true;
      _vm.enterBackground();
    } else if (state == AppLifecycleState.resumed && _inBackground) {
      // `resumed` también llega tras un `inactive` corto (diálogos del
      // sistema, cortina de notificaciones), donde no hay nada que refrescar.
      _inBackground = false;
      _vm.enterForeground();
      _onResumed();
    }
  }

  Future<void> _onResumed() async {
    if (_gpsDialog case final dialog? when dialog.isActive) {
      // Quien abrió el aviso vuelve a mirar el GPS al cerrarse y sigue.
      Navigator.of(context).removeRoute(dialog);
      return;
    }
    if (await _ensureLocation()) await _vm.refreshPosition();
  }

  // ── GPS y permisos ───────────────────────────────────────────────────────

  /// [explainPermission]: preguntar antes de mostrar el diálogo del sistema.
  Future<bool> _ensureLocation({bool explainPermission = true}) async {
    if (!mounted || _requestingPermissions) return false;
    _requestingPermissions = true;
    try {
      if (!await _ensureGpsOn()) return false;
      if (await _vm.hasLocationPermission()) return true;
      if (explainPermission) {
        if (!mounted || !await askLocationPermission(context)) return false;
      }
      if (await _vm.requestLocationPermission()) return true;
      _snack('Permiso de ubicación no concedido.');
      return false;
    } finally {
      _requestingPermissions = false;
    }
  }

  Future<bool> _ensureGpsOn() async {
    if (!await _vm.isGpsOn()) {
      if (!mounted) return false;
      final asking = askToEnableGps(context);
      // Ya está arriba (se abre sin esperar): se guarda su ruta, como en el
      // inicio del cliente.
      Navigator.of(context).popUntil((route) {
        _gpsDialog = route;
        return true;
      });
      final open = await asking;
      _gpsDialog = null;
      if (open) {
        await _vm.openGpsSettings();
        await Future<void>.delayed(const Duration(milliseconds: 800));
      }
      if (!await _vm.isGpsOn()) {
        _gpsPromptShown = true;
        _snack('GPS no está activo. Actívelo para continuar.');
        return false;
      }
    }
    if (_gpsPromptShown && mounted) {
      _gpsPromptShown = false;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    return true;
  }

  /// Permiso "siempre": se pide la primera vez que se conecta, para que el aviso se vea sin
  /// esperar una solicitud (Google Play lo exige a la vista), y es obligatorio
  /// al tomar un viaje.
  ///
  /// Una sola pregunta a la vez: si "Aceptar" y un viaje asignado la piden
  /// juntos, los dos esperan la misma en vez de apilar avisos.
  Future<bool> _ensureBackgroundLocation() => _askingBackground ??=
      _askBackgroundLocation().whenComplete(() => _askingBackground = null);
  Future<bool>? _askingBackground;

  Future<bool> _askBackgroundLocation() async {
    if (await _vm.hasBackgroundPermission()) return true;
    if (!mounted || !await explainBackgroundLocation(context)) return false;
    // Android no concede "siempre" sin la normal.
    final located =
        await _vm.hasLocationPermission() ||
        await _vm.requestLocationPermission();
    if (located && await _vm.requestBackgroundPermission()) return true;
    if (mounted && await askToOpenLocationSettings(context)) {
      await _vm.openAppSettings();
    }
    return false;
  }

  void _snack(String message, {Color? color}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ── Eventos del ViewModel ────────────────────────────────────────────────

  void _onEvent(DriverHomeEvent event) {
    if (!mounted) return;
    switch (event) {
      case TripAssigned(:final requestId):
        _enterTrip(requestId);
      case RequestClosed(:final cancelledByClient):
        _snack(
          cancelledByClient
              ? 'El cliente canceló la solicitud.'
              : 'La solicitud ya no está disponible: otro conductor la tomó o '
                    'el cliente la canceló.',
          color: AppColores.error,
        );
      case FirstTripCompleted():
        unawaited(_offerRechargeAfterFirstTrip());
    }
  }

  /// Después de la entrada (calificar el viaje, permisos): no se apila
  /// encima de esos avisos.
  Future<void> _offerRechargeAfterFirstTrip() async {
    await _entering;
    if (!mounted || _enteringTrip) return;
    if (await showFirstTripDone(context) && mounted) _toWallet();
  }

  void _toWallet() => Navigator.of(context).pushNamed(RutasApp.saldoConductor);

  /// Cierra lo que haya encima del inicio (hojas, diálogos, otra pantalla).
  void _popToHome() {
    final home = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == home || route.isFirst);
  }

  Future<void> _enterTrip(String requestId) async {
    if (_enteringTrip) return;
    _enteringTrip = true;
    // El viaje ya está asignado: el permiso se pide, pero no lo frena.
    await _ensureBackgroundLocation();
    if (!mounted) return;
    _vm.closeRequest();
    // Si no, el viaje reemplazaría a una hoja abierta y no al inicio.
    _popToHome();
    await DriverHomeNavigation.toTrip(context, requestId);
  }

  // ── Acciones ─────────────────────────────────────────────────────────────

  bool _toggling = false;

  Future<void> _toggleConnection() async {
    // Un segundo toque mientras se pregunta el permiso lo desconectaría.
    if (_toggling) return;
    _toggling = true;
    try {
      await _changeConnection();
    } finally {
      _toggling = false;
    }
  }

  Future<void> _changeConnection() async {
    final wasConnected = _vm.isConnected;
    // Si dice que no, se conecta igual: al aceptar un viaje se vuelve a pedir.
    if (!wasConnected && !await _vm.hasBackgroundPermission()) {
      if (await _vm.takeBackgroundNotice()) {
        await _ensureBackgroundLocation();
      } else if (!await _vm.hasLocationPermission()) {
        await _ensureLocation();
      }
      // Mientras se preguntaba pudo entrar un viaje.
      if (!mounted || _enteringTrip) return;
    }
    if (_vm.isConnected != wasConnected) return;
    await _vm.toggleConnection.execute();
    if (_vm.toggleConnection.result case Error(:final error)) _snack('$error');
  }

  Future<void> _accept() async {
    if (_accepting || _enteringTrip) return;
    // Antes que la primera carrera y el permiso: no podría aceptar igual.
    if (_vm.identityAlert case final state?) return _explainIdentity(state);
    if (_vm.registrationAlert case final state?) {
      return _explainRegistration(state);
    }
    if (_cardBlock case final card?) return _explainCard(card);
    setState(() => _accepting = true);
    try {
      if (_vm.firstTripNotice && !await showFirstTripNotice(context)) return;
      if (!mounted || _enteringTrip) return;
      final allowed = await _ensureBackgroundLocation();
      // Mientras se preguntaba pudo entrar otro viaje: el aviso caería encima.
      if (!mounted || _enteringTrip) return;
      if (!allowed) {
        mostrarAvisoAdvertencia(
          context,
          titulo: 'Ubicación en segundo plano',
          mensaje: 'Actívala para poder aceptar viajes.',
        );
        return;
      }
      // Si sale bien, al viaje se entra por el evento `TripAssigned`.
      await _vm.accept.execute();
      // Mientras tanto pudo entrar otro viaje: el aviso caería encima.
      if (!mounted || _enteringTrip) return;
      if (_vm.accept.result case Error(:final error)) _explainRejection(error);
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _counteroffer() async {
    if (_enteringTrip) return;
    if (_vm.identityAlert case final state?) return _explainIdentity(state);
    if (_vm.registrationAlert case final state?) {
      return _explainRegistration(state);
    }
    if (_cardBlock case final card?) return _explainCard(card);
    if (_vm.firstTripNotice && !await showFirstTripNotice(context)) return;
    if (!mounted || _enteringTrip) return;
    await showCounterofferSheet(context, _vm);
    if (!mounted) return;
    switch (_vm.sendCounteroffer.result) {
      case Error(error: InsufficientBalanceException(:final required)):
        _vm.sendCounteroffer.clearResult();
        await _offerRecharge(required);
      case Error(error: IdentityRequiredException(:final state)):
        _vm.sendCounteroffer.clearResult();
        await _explainIdentity(state);
      case Error(error: CardRequiredException()):
        _vm.sendCounteroffer.clearResult();
        await _explainCard(_rejectedCard);
      default:
    }
  }

  /// Con la tarjeta exigida y sin ella no se pregunta al servidor (004 RF-19).
  VehicleCard? get _cardBlock => _vm.requiresCard ? _vm.cardAlert : null;

  /// El servidor rechazó por la tarjeta: la que se conoce o, si aquí parecía
  /// en regla (placa recién cambiada), una por subir.
  VehicleCard get _rejectedCard =>
      _vm.cardAlert ?? VehicleCard(type: _vm.vehicleType);

  /// La solicitud sigue en pantalla; el principal lleva a la captura.
  Future<void> _explainCard(VehicleCard card) async {
    if (await showCardRequired(context, card) && mounted) _toCard(card.type);
  }

  void _toCard(String type) => _vm.isVehicleComplete
      ? Navigator.of(
          context,
        ).pushNamed(RutasApp.tarjetaPropiedad, arguments: {'tipo': type})
      : DriverHomeNavigation.toVehicles(context);

  Future<void> _explainRegistration(RegistrationState state) async {
    final go = await showRegistrationRequired(
      context,
      state,
      reason: _vm.registrationRejection,
    );
    if (go && mounted) DriverHomeNavigation.toDriverRegistration(context);
  }

  /// 002 RF-48: la solicitud sigue en pantalla; el principal lleva a validar
  /// o, si se bloqueó, al chat de soporte.
  Future<void> _explainIdentity(IdentityState? state) async {
    // El servidor responde lo mismo a quien está validado sin el registro
    // aprobado: validar otra vez no lo arregla.
    final registration = _vm.registrationAlert;
    if (_vm.identityAlert == null && registration != null) {
      return _explainRegistration(registration);
    }
    final go = await showIdentityRequired(
      context,
      state: state,
      commissionMode: _vm.commissionMode,
    );
    if (!go || !mounted) return;
    final navigator = Navigator.of(context);
    if (state == IdentityState.blocked) {
      unawaited(
        navigator.pushNamed(
          RutasApp.soporteChat,
          arguments: {'userType': 'conductor'},
        ),
      );
    } else {
      unawaited(navigator.pushNamed(RutasApp.validarIdentidad));
    }
  }

  Future<void> _offerRecharge(int required) async {
    if (await showRechargeNeeded(context, required: required) && mounted) {
      _toWallet();
    }
  }

  void _explainRejection(Exception error) {
    switch (error) {
      case InsufficientBalanceException(:final required):
        unawaited(_offerRecharge(required));
        return;
      case IdentityRequiredException(:final state):
        unawaited(_explainIdentity(state));
        return;
      case CardRequiredException():
        unawaited(_explainCard(_rejectedCard));
        return;
      case FareChangedException(:final newFare):
        return mostrarAvisoAdvertencia(
          context,
          titulo: 'El valor cambió',
          mensaje:
              'El cliente cambió el valor a ${pesos(newFare)}. '
              'Revísalo y decide de nuevo.',
        );
      default:
    }
    mostrarAvisoAdvertencia(
      context,
      titulo: error is RequestUnavailableException
          ? 'Solicitud no disponible'
          : 'No se pudo aceptar',
      mensaje: '$error',
    );
  }

  // ── Vista ────────────────────────────────────────────────────────────────

  void _onTabTap(int index) => setState(() {
    _tab = index;
    _visitedTabs.add(index);
  });

  Widget _lazyTab(int index, Widget Function() build) =>
      _visitedTabs.contains(index) ? build() : const SizedBox.shrink();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DriverHomeViewModel>();
    final selected = vm.selected;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // El mapa llega hasta arriba; las otras pestañas traen su AppBar.
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
      child: PopScope(
        // Atrás cierra la solicitud o vuelve a Inicio; no sale de la app.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (selected != null) {
            _closeRequest();
          } else if (_tab != DriverBottomBar.home) {
            _onTabTap(DriverBottomBar.home);
          }
        },
        child: Scaffold(
          backgroundColor: context.palette.background,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              PromotionListener(
                audience: PromotionAudience.drivers,
                enabled: _promotionsEnabled,
              ),
              Positioned.fill(
                child: IndexedStack(
                  index: _tab,
                  sizing: StackFit.expand,
                  children: [
                    // Oculto y no desmontado: al volver, la foto y el mapa
                    // siguen ahí en vez de cargar otra vez.
                    Offstage(
                      offstage: selected != null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _home(vm),
                          HomeEntryCover(
                            isReady: vm.isReady,
                            failed: vm.profileFailed,
                            onRetry: vm.retryProfile,
                          ),
                        ],
                      ),
                    ),
                    _lazyTab(
                      DriverBottomBar.trips,
                      () => const TripHistoryScreen(asDriver: true),
                    ),
                    _lazyTab(
                      DriverBottomBar.comments,
                      () => const DriverCommentsScreen(),
                    ),
                    _lazyTab(
                      DriverBottomBar.account,
                      () => const AccountScreen(isDriver: true),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  offset: selected == null ? const Offset(0, 1) : Offset.zero,
                  child: selected == null
                      ? const SizedBox.shrink()
                      : RequestPreviewCard(
                          key: ValueKey(selected.id),
                          request: selected,
                          driver: vm.position,
                          isMoto: vm.isMoto,
                          owesPenalty: vm.owesPenalty,
                          pickupRoute: vm.pickupRoute,
                          tripRoute: vm.tripRoute,
                          isAcceptLoading: _accepting,
                          onClose: _closeRequest,
                          onAccept: _accept,
                          onCounterOffer: _counteroffer,
                        ),
                ),
              ),
              // Pausa por cancelaciones: tapa todo el inicio; sin pausa no
              // pinta nada.
              Positioned.fill(
                child: Offstage(
                  offstage: _tab != DriverBottomBar.home,
                  child: const DriverPauseOverlay(),
                ),
              ),
            ],
          ),
          bottomNavigationBar: selected == null
              ? DriverBottomBar(
                  key: _tourMenu,
                  selectedIndex: _tab,
                  onTap: _onTabTap,
                )
              : null,
        ),
      ),
    );
  }

  Future<void> _openPayments() async {
    _vm.dismissPaymentsHint();
    final uid = _vm.userId;
    final account = await _vm.loadAccount();
    if (!mounted) return;
    if (uid == null || account == null) {
      // Sin red: queda Cuenta → Datos del conductor.
      return _onTabTap(DriverBottomBar.account);
    }
    await DriverHomeNavigation.toPaymentAccounts(
      context,
      uid,
      account.payments,
    );
  }

  void _closeRequest() {
    if (!_enteringTrip) _vm.closeRequest();
  }

  Widget _home(DriverHomeViewModel vm) {
    final headerTop = MediaQuery.paddingOf(context).top + 8;
    // Lo que ocupa la cabecera: el conductor se centra en el mapa libre.
    const headerHeight = 60.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (vm.selected == null) _homeHeight = constraints.maxHeight;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              // El alto libre cambia con la hoja: es lo que se deja a la
              // vista, sin redimensionar el mapa en cada cuadro.
              child: LayoutBuilder(
                builder: (context, free) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: _homeHeight,
                      child: DriverIdleMap(
                        position: vm.position,
                        isReady: vm.isReady,
                        isConnected: vm.isConnected,
                        isVisible:
                            vm.selected == null && _tab == DriverBottomBar.home,
                        isMoto: vm.isMoto,
                        requests: vm.isConnected ? vm.requests : const [],
                        isNew: vm.isNew,
                        onRequestTap: vm.openRequest,
                        padding: EdgeInsets.only(
                          top: headerTop + headerHeight,
                          bottom: math.max(0, _homeHeight - free.maxHeight),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      top: headerTop + headerHeight,
                      child: SizedBox.expand(key: _tourMap),
                    ),
                    Positioned(
                      top: headerTop,
                      left: 16,
                      right: 16,
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: DriverHeader(
                            profileKey: _tourProfile,
                            name: vm.displayName,
                            photoUrl: vm.photoUrl,
                            rating: vm.rating,
                            ratingCount: vm.ratingCount,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: headerTop + headerHeight + 12,
                      left: 16,
                      right: 16,
                      child: Center(
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 640),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [
                              // Primero: su punta sale de la foto del
                              // conductor, en el encabezado.
                              if (vm.showPaymentsHint)
                                HintBalloon(
                                  message:
                                      'Configura tus medios de pago: '
                                      'registra tu Nequi o tu cuenta para '
                                      'que el cliente sepa a dónde '
                                      'transferirte. Toca aquí.',
                                  onTap: _openPayments,
                                  onClose: _vm.dismissPaymentsHint,
                                ),
                              if (vm.identityAlert case final state?)
                                IdentityStatusBanner(
                                  state: state,
                                  commissionMode: vm.commissionMode,
                                  onTap: () => Navigator.of(
                                    context,
                                  ).pushNamed(RutasApp.validarIdentidad),
                                ),
                              if (vm.registrationAlert case final state?)
                                StatusBanner(
                                  notice: registrationNotice(
                                    state,
                                    reason: vm.registrationRejection,
                                  )!,
                                  onTap: () =>
                                      DriverHomeNavigation.toDriverRegistration(
                                        context,
                                      ),
                                ),
                              if (vm.cardAlert case final card?)
                                StatusBanner(
                                  notice: cardNotice(
                                    state: card.state,
                                    vehicleType: card.type,
                                    requiresCard: vm.requiresCard,
                                    commissionMode: vm.commissionMode,
                                    reason: card.rejection?.reason,
                                  ),
                                  onTap: () => _toCard(card.type),
                                ),
                              if (vm.showLowBalance)
                                _LowBalanceBanner(onRecharge: _toWallet),
                              // Anuncio de un negocio; sin anuncios no
                              // ocupa espacio. Con solicitudes en el
                              // mapa se quita, para no taparlas.
                              if (!vm.isConnected || vm.requests.isEmpty)
                                AdsCarousel(
                                  audience: PromotionAudience.drivers,
                                  compact: true,
                                  // Crece con la letra del sistema.
                                  height: math.max(
                                    72,
                                    MediaQuery.textScalerOf(context).scale(20) *
                                            2 +
                                        20,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            DriverSheet(
              key: _tourConnect,
              isConnected: vm.isConnected,
              isLoading: !vm.isProfileLoaded || vm.toggleConnection.running,
              isMoto: vm.isMoto,
              requests: vm.requests,
              isNew: vm.isNew,
              onToggleConnection: _toggleConnection,
              onOpenRequest: vm.openRequest,
            ),
          ],
        );
      },
    );
  }
}

/// Aviso fijo de RF-22: sin saldo no podrá aceptar. No dice que dejará de
/// recibir solicitudes: le siguen llegando (RF-16).
class _LowBalanceBanner extends StatelessWidget {
  const _LowBalanceBanner({required this.onRecharge});

  final VoidCallback onRecharge;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: palette.surface,
      elevation: 3,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          spacing: 12,
          children: [
            const Icon(
              Icons.account_balance_wallet_rounded,
              color: AppColores.primary,
            ),
            Expanded(
              child: Text(
                '${DriverStatus.topUpMessage}. Mínimo '
                '${pesos(DriverStatus.minBalance)}.',
                style: TextStyle(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ),
            AppButton(
              label: 'Abonar',
              onPressed: onRecharge,
              expand: false,
              height: 44,
            ),
          ],
        ),
      ),
    );
  }
}
