import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/caracteristicas/anuncios/dominio/entidades/promocion.dart';
import 'package:taxi_app/caracteristicas/anuncios/presentacion/widgets/oyente_promociones.dart';
import 'package:taxi_app/caracteristicas/sancion_conductor/presentacion/widgets/pausa_cancelaciones_overlay.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/paso_tour.dart';
import 'package:taxi_app/caracteristicas/tour_introductorio/presentacion/tour_introductorio.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/services/services.dart';
import 'package:taxi_app/core/services/soporte_notification_service.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/screens/usuario_conductor/presentacion/view/activacion_servicio_view.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/campana_notificaciones.dart';

import 'connect_button.dart';
import 'counteroffer_sheet.dart';
import 'driver_bottom_bar.dart';
import 'driver_home_dialogs.dart';
import 'driver_home_navigation.dart';
import 'driver_idle_map.dart';
import 'driver_profile_card.dart';
import 'incoming_requests_list.dart';
import 'request_preview_card.dart';

/// Inicio del conductor: conectarse, ver las solicitudes cercanas y
/// aceptarlas o contraofertar.
class DriverHomeScreen extends StatelessWidget {
  const DriverHomeScreen({super.key, this.showWelcome = false});

  /// Llegó desde la notificación "Membresía activada".
  final bool showWelcome;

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
      welcomeIfActive: showWelcome,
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
  bool _gpsDialogOpen = false;
  bool _requestingPermissions = false;
  bool _membershipDialogOpen = false;
  bool _enteringTrip = false;

  /// Cubre también la pregunta del permiso, antes de que [_vm] acepte.
  bool _accepting = false;
  bool _inBackground = false;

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
    _startLegacyServices();
    _events = _vm.events.listen(_onEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _vm.start();
      _enter();
    });
  }

  // ponytail: servicios globales todavía en `core/`; se van con las features
  // de notificaciones, soporte y viaje del conductor.
  void _startLegacyServices() {
    void guard(Future<void> Function() action) => unawaited(
      Future.sync(action).catchError(
        (Object e, StackTrace st) =>
            ErrorReporter.report(e, st, reason: 'DriverHomeScreen'),
      ),
    );
    guard(NotificacionesServicio.instance.init);
    // Por si el viaje anterior no alcanzó a detener el rastreo.
    guard(stopBackgroundTrackingService);
    final uid = _vm.userId;
    if (uid != null && uid.isNotEmpty) {
      SoporteNotificationService.instance.iniciarEscuchaUsuario(uid);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _events?.cancel();
    SoporteNotificationService.instance.detenerEscuchaUsuario();
    _promotionsEnabled.dispose();
    super.dispose();
  }

  // ── Entrada ──────────────────────────────────────────────────────────────

  Future<void> _enter() async {
    try {
      if (!await _ensureLocation(explainPermission: false)) return;
      await _vm.prepareLocation();
      await _maybeShowTour();
    } finally {
      if (mounted) _promotionsEnabled.value = true;
    }
  }

  Future<void> _maybeShowTour() async {
    final uid = _vm.userId;
    if (uid == null || !mounted || _vm.selected != null) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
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
          descripcion:
              'Activa este botón para empezar a recibir solicitudes. '
              'Necesitas la membresía activa; si no la tienes, te mostramos '
              'cómo activarla.',
          radio: 16,
        ),
        PasoTour(
          objetivo: _tourMap,
          icono: Icons.local_taxi_rounded,
          titulo: 'Solicitudes cercanas',
          descripcion:
              'Conectado, las solicitudes de pasajeros cerca aparecen aquí '
              'sobre el mapa. Toca una para ver el recorrido, aceptarla o '
              'proponer otro valor.',
        ),
        PasoTour(
          objetivo: _tourMenu,
          icono: Icons.menu_rounded,
          titulo: 'Menú',
          descripcion:
              'En "Más opciones" encuentras tu historial, comentarios y '
              'ayuda. En "Tú", tu perfil y tu vehículo.',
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
    } else if (state == AppLifecycleState.resumed && _inBackground) {
      // `resumed` también llega tras un `inactive` corto (diálogos del
      // sistema, cortina de notificaciones), donde no hay nada que refrescar.
      _inBackground = false;
      _onResumed();
    }
  }

  Future<void> _onResumed() async {
    if (_gpsDialogOpen) {
      // Quien abrió el aviso vuelve a mirar el GPS al cerrarse y sigue.
      Navigator.of(context).pop();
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
      _gpsDialogOpen = true;
      final open = await askToEnableGps(context);
      _gpsDialogOpen = false;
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

  /// Permiso "siempre": se pide recién al tomar un viaje, que es cuando hace
  /// falta.
  Future<bool> _ensureBackgroundLocation() async {
    if (await _vm.hasBackgroundPermission()) return true;
    if (!mounted || !await explainBackgroundLocation(context)) return false;
    if (await _vm.requestBackgroundPermission()) return true;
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
      case MembershipActivated():
        _welcomeMember();
    }
  }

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

  Future<void> _welcomeMember() async {
    // Estaba en la modal de activación, o en la de pago encima de ella.
    if (_membershipDialogOpen) _popToHome();
    await showMembershipWelcome(context);
    if (!mounted || await _vm.hasBackgroundPermission()) return;
    if (await _ensureLocation()) await _vm.prepareLocation();
  }

  // ── Acciones ─────────────────────────────────────────────────────────────

  Future<void> _toggleConnection() async {
    if (!_vm.hasMembership) {
      if (_membershipDialogOpen) return;
      _membershipDialogOpen = true;
      await mostrarBienvenidaConductorDialog(
        context,
        onVolverCliente: _switchToClient,
      );
      _membershipDialogOpen = false;
      return;
    }
    await _vm.toggleConnection.execute();
    if (_vm.toggleConnection.result case Error(:final error)) _snack('$error');
  }

  /// Navega aunque no se pueda guardar: quedarse en una pantalla de conductor
  /// sin membresía es peor, y el próximo arranque lo reconcilia.
  Future<void> _switchToClient() async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final messenger = ScaffoldMessenger.of(context);
    await _vm.switchToClient.execute();
    if (!mounted) return;
    final saved = _vm.switchToClient.completed;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const ClientHomeScreen()),
      (_) => false,
    );
    if (!saved) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo guardar el cambio de modo. Al reiniciar la app '
            'podrías volver a entrar como conductor.',
          ),
        ),
      );
    }
  }

  Future<void> _accept() async {
    if (_accepting || _enteringTrip) return;
    setState(() => _accepting = true);
    try {
      if (!await _ensureBackgroundLocation()) {
        if (!mounted) return;
        mostrarAvisoAdvertencia(
          context,
          titulo: 'Ubicación en segundo plano',
          mensaje: 'Actívala para poder aceptar viajes.',
        );
        return;
      }
      // Si sale bien, al viaje se entra por el evento `TripAssigned`.
      await _vm.accept.execute();
      if (!mounted) return;
      if (_vm.accept.result case Error(:final error)) _explainRejection(error);
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  void _explainRejection(Exception error) {
    final needsMembership = error is MembershipInactiveException;
    mostrarAvisoAdvertencia(
      context,
      titulo: switch (error) {
        MembershipInactiveException() => 'Activa tu membresía',
        RequestUnavailableException() => 'Solicitud no disponible',
        _ => 'No se pudo aceptar',
      },
      mensaje: '$error',
      accion: needsMembership ? 'Activar' : null,
      onAccion: needsMembership
          ? () => DriverHomeNavigation.toActivation(context)
          : null,
    );
  }

  // ── Vista ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<DriverHomeViewModel>();
    final palette = context.palette;
    if (vm.isPreparingLocation) return const _PreparingLocation();

    final selected = vm.selected;
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: palette.background,
        resizeToAvoidBottomInset: false,
        appBar: selected == null ? _appBar(context) : null,
        body: SafeArea(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              OyentePromociones(
                publico: AudienciaPromocion.conductores,
                habilitado: _promotionsEnabled,
              ),
              if (selected == null) _home(vm),
              // `fill` y no `bottom` suelto: la tarjeta mide contra el alto
              // real de la pantalla y quedaba corrida hacia arriba.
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
                          pickupRoute: vm.pickupRoute,
                          tripRoute: vm.tripRoute,
                          isAcceptLoading: _accepting,
                          onClose: () {
                            if (!_enteringTrip) vm.closeRequest();
                          },
                          onAccept: _accept,
                          onCounterOffer: () {
                            if (!_enteringTrip) {
                              showCounterofferSheet(context, vm);
                            }
                          },
                        ),
                ),
              ),
              // Pausa por cancelaciones: tapa todo el inicio; sin pausa no
              // pinta nada.
              const Positioned.fill(child: PausaCancelacionesOverlay()),
            ],
          ),
        ),
        bottomNavigationBar: selected == null
            ? DriverBottomBar(key: _tourMenu)
            : null,
      ),
    );
  }

  Widget _home(DriverHomeViewModel vm) {
    final radius = BorderRadius.circular(12.r);
    return Column(
      children: [
        Padding(
          key: _tourProfile,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: DriverProfileCard(
            name: vm.displayName,
            photoUrl: vm.photoUrl,
            rating: vm.rating,
            ratingCount: vm.ratingCount,
          ),
        ),
        SizedBox(height: 12.h),
        Expanded(
          child: Padding(
            key: _tourMap,
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 7.h),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: context.palette.borderSubtle,
                  width: 1.2,
                ),
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DriverIdleMap(position: vm.position),
                    Positioned(
                      top: 12.h,
                      left: 12.w,
                      right: 12.w,
                      child: IncomingRequestsList(
                        requests: vm.requests,
                        onTap: vm.openRequest,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Padding(
          key: _tourConnect,
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 16.h),
          child: ConnectButton(
            isConnected: vm.isConnected,
            isLoading: !vm.isProfileLoaded || vm.toggleConnection.running,
            onPressed: _toggleConnection,
          ),
        ),
      ],
    );
  }

  /// Sin título: se funde con el fondo, y la barra de estado también.
  AppBar _appBar(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AppBar(
      backgroundColor: context.palette.background,
      foregroundColor: context.palette.textPrimary,
      elevation: 0,
      automaticallyImplyLeading: false,
      actions: const [CampanaNotificaciones(), SizedBox(width: 8)],
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: context.palette.background,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
    );
  }
}

class _PreparingLocation extends StatelessWidget {
  const _PreparingLocation();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          SizedBox(height: 12.h),
          Text(
            'Preparando ubicación...',
            style: TextStyle(
              color: context.palette.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ),
  );
}
