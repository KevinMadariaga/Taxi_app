import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:provider/provider.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/vistas/viaje_cliente_screen.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/client_home/widgets/client_home_screen.dart';
import 'package:taxi_app/ui/core/widgets/vehicle_fare_sheet.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

import 'change_offer_dialog.dart';
import 'counteroffers_dialog.dart';
import 'search_status_panel.dart';
import 'trip_search_map.dart';

/// "Buscando conductor": mapa con los conductores cercanos arriba y el estado
/// de la búsqueda abajo. Sale sola al viaje cuando un conductor acepta, o al
/// inicio si la solicitud termina.
class TripSearchScreen extends StatefulWidget {
  const TripSearchScreen({super.key, required this.requestId, this.pickup});

  final String requestId;

  /// Recogida elegida en el detalle: centra el mapa sin esperar al GPS.
  final LatLng? pickup;

  @override
  State<TripSearchScreen> createState() => _TripSearchScreenState();
}

class _TripSearchScreenState extends State<TripSearchScreen>
    with WidgetsBindingObserver {
  late final TripSearchViewModel _vm = TripSearchViewModel(
    requestId: widget.requestId,
    trips: context.read(),
    presence: context.read(),
    alerts: context.read(),
    session: context.read(),
    routes: context.read(),
    location: context.read(),
    auth: context.read(),
    pickup: switch (widget.pickup) {
      final p? => Coordinates(p.latitude, p.longitude),
      null => null,
    },
  );

  /// Alguien ya reclamó la salida. Síncrona y sin vuelta atrás: dos
  /// disparos a la vez (el reloj de inactividad y el barrido del servidor
  /// caen en el mismo minuto) navegaban dos veces con `clearStackOnNext` y
  /// Flutter cerraba la app al quedar el Navigator vacío.
  bool _exiting = false;

  /// Aceptando una oferta: la modal de ofertas no se reabre.
  bool _goingToTrip = false;

  bool _offersOpen = false;
  bool _closingOffers = false;
  bool _editOpen = false;
  bool _suggestionOpen = false;
  final _responding = <String>{};

  bool get _anyModalOpen => _offersOpen || _editOpen || _suggestionOpen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm.addListener(_onVmChanged);
    _vm.start(onAssigned: _onAssigned, onEnded: _onEnded);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_onVmChanged);
    _vm.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _vm.onLifecycle(state);

  void _onVmChanged() {
    if (!mounted) return;
    _handleEvent();
    _maybeShowOffers();
  }

  // ── Salidas ──────────────────────────────────────────────────────────────

  bool _claimExit() {
    if (_exiting || !mounted) return false;
    setState(() => _exiting = true);
    _vm.markEnded();
    return true;
  }

  /// Cierra lo que haya encima: con un modal arriba, el `pushReplacement`
  /// de la transición reemplazaba ESE modal y esta pantalla quedaba viva
  /// debajo del viaje.
  Future<void> _closeModals() async {
    final hadModal = _anyModalOpen;
    _offersOpen = _editOpen = _suggestionOpen = false;
    cerrarRutasSobre(context);
    if (hadModal) await Future<void>.delayed(const Duration(milliseconds: 300));
  }

  /// Orden obligatorio: dejar de escuchar ANTES de escribir; si no, el
  /// listener ve su propia escritura y dispara una segunda salida.
  Future<bool> _leave() async {
    await _closeModals();
    if (!mounted) return false;
    await _vm.stopWatching();
    return mounted;
  }

  void _goToTrip() {
    _vm.stopTracking();
    unawaited(
      navigateWithIntermediateLoader(
        context: context,
        nextBuilder: (_) => ViajeClienteScreen(
          viajeId: widget.requestId,
          currentUserId: _vm.userId,
        ),
        title: 'Conductor encontrado',
        subtitle: 'Preparando tu ruta y detalles del viaje...',
      ),
    );
  }

  void _goHome({
    required String title,
    required String subtitle,
    required IconData icon,
    Color accent = AppColores.warning,
  }) {
    _vm.stopTracking();
    unawaited(
      navigateWithIntermediateLoader(
        context: context,
        nextBuilder: (_) => const ClientHomeScreen(),
        title: title,
        subtitle: subtitle,
        icon: icon,
        accentColor: accent,
        drawCheck: false,
        delay: const Duration(milliseconds: 1600),
        clearStackOnNext: true,
      ),
    );
  }

  Future<void> _onAssigned() async {
    if (!_claimExit()) return;
    _goingToTrip = true;
    if (await _leave()) _goToTrip();
  }

  /// Terminó sin conductor por otra vía (admin, barrido del servidor, "sin
  /// respuesta", documento borrado). Ya está cerrada: solo hay que salir.
  Future<void> _onEnded(String status) async {
    if (_goingToTrip || !_claimExit()) return;
    if (!await _leave()) return;
    final noAnswer = status == SolicitudEstado.sinRespuesta;
    _goHome(
      title: noAnswer ? 'Sin conductores disponibles' : 'Búsqueda finalizada',
      subtitle: noAnswer
          ? 'Ningún conductor respondió a tu solicitud. Intenta de nuevo.'
          : 'Tu solicitud ya no está activa. Puedes pedir otro viaje.',
      icon: Icons.info_outline_rounded,
    );
  }

  Future<void> _cancel() async {
    if (!_claimExit()) return;
    if (!await _leave()) return;
    await _vm.cancel.execute();
    if (!mounted) return;
    _goHome(
      title: 'Viaje cancelado',
      subtitle: 'Has cancelado la búsqueda.',
      icon: Icons.close_rounded,
      accent: AppColores.error,
    );
  }

  Future<void> _cancelForInactivity() async {
    // La salida ya la reclamó `_handleEvent`.
    if (!mounted || !_exiting) return;
    if (!await _leave()) return;
    final status = await _vm.cancelForInactivity();
    if (!mounted) return;
    // Un conductor aceptó un instante antes: no dejarlo fuera de su viaje.
    if (status == SolicitudEstado.asignado) return _goToTrip();
    final cancelled = status == null;
    _goHome(
      title: cancelled ? 'Búsqueda cancelada' : 'Búsqueda finalizada',
      subtitle: cancelled
          ? 'Se canceló tu solicitud automáticamente por inactividad.'
          : 'Tu solicitud ya no está activa. Puedes pedir otro viaje.',
      icon: Icons.timer_off_rounded,
    );
  }

  /// "Avísame": la escritura va ANTES de reclamar la salida; si falla, el
  /// cliente sigue aquí con la búsqueda intacta.
  Future<void> _notifyMeLater() async {
    if (!_vm.notifyWhenFound) {
      await _vm.enableNotify.execute();
      if (!mounted) return;
      if (_vm.enableNotify.error) {
        return _snack('No se pudo guardar. Revisa tu conexión.');
      }
    }
    if (!_claimExit()) return;
    if (!await _leave() || !mounted) return;
    _vm.stopTracking();
    _snack('Seguimos buscando. Te avisaremos cuando lo encontremos.');
    unawaited(
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(RutasApp.clienteInicio, (_) => false),
    );
  }

  void _snack(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  // ── Ofertas y edición ────────────────────────────────────────────────────

  Future<void> _accept(String driverId) async {
    if (_responding.contains(driverId) || _goingToTrip) return;
    _responding.add(driverId);
    _goingToTrip = true;
    await _closeModals();
    if (!mounted) return;
    await _vm.acceptOffer.execute(driverId);
    if (!mounted) return;
    if (_vm.acceptOffer.error) {
      _responding.remove(driverId);
      _goingToTrip = false;
      return _snack('No se pudo aceptar la oferta.');
    }
    await _onAssigned();
  }

  /// Solo quita ESA oferta: si era la última, el modal se cierra solo.
  Future<void> _reject(String driverId) async {
    if (!_responding.add(driverId)) return;
    await _vm.rejectOffer.execute(driverId);
    if (!mounted) return;
    _responding.remove(driverId);
    if (_vm.rejectOffer.error) _snack('No se pudo rechazar la oferta.');
  }

  Future<void> _editOffer() async {
    _editOpen = true;
    final choice = await showVehicleFareSheet(
      context,
      initial: _vm.vehicle,
      fareFor: _vm.fareFor,
      validate: (digits, type) => _vm.validateFare(
        digits.replaceAll(RegExp(r'[^0-9]'), ''),
        type: type,
      ),
      title: 'Editar oferta',
      subtitle: 'Cambia el valor o el vehículo de tu búsqueda.',
      action: 'Guardar cambios',
    );
    _editOpen = false;
    if (choice == null || !mounted) return;
    await _vm.editOffer.execute(choice);
    if (mounted && _vm.editOffer.error) {
      _snack('No se pudo actualizar. Intenta de nuevo.');
    }
  }

  /// Cambio de un toque desde el aviso: el servidor reparte de nuevo a los
  /// conductores del tipo nuevo.
  Future<void> _changeVehicle(bool toMoto) async {
    await _vm.changeVehicle.execute(
      toMoto ? VehicleType.moto : VehicleType.carro,
    );
    if (mounted && _vm.changeVehicle.error) {
      _snack('No se pudo cambiar. Intenta de nuevo.');
    }
  }

  void _maybeShowOffers() {
    if (_offersOpen || _suggestionOpen || _vm.ended || _goingToTrip) return;
    if (_vm.offers.isEmpty) return;
    _offersOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _offersOpen = false;
        return;
      }
      showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => CounteroffersDialog(
          vm: _vm,
          responding: _responding,
          onAccept: _accept,
          onReject: _reject,
          onEmpty: _closeOffers,
        ),
      ).whenComplete(() {
        _offersOpen = false;
        _closingOffers = false;
        // Pudieron llegar ofertas nuevas mientras se cerraba.
        if (mounted && !_vm.ended && !_goingToTrip) _maybeShowOffers();
      });
    });
  }

  /// Con el context de la pantalla, una sola vez: el del diálogo en plena
  /// animación de salida hacía un doble pop que sacaba esta pantalla.
  void _closeOffers() {
    if (!mounted || !_offersOpen || _closingOffers) return;
    _closingOffers = true;
    Navigator.of(context).maybePop();
  }

  // ── Hitos ────────────────────────────────────────────────────────────────

  /// Se consume ANTES del post-frame: si no, un rebuild intermedio volvía a
  /// entrar y disparaba el mismo hito dos veces.
  void _handleEvent() {
    final event = _vm.pendingEvent;
    if (event == null) return;
    _vm.consumeEvent();
    if (_vm.ended || _goingToTrip || _exiting) return;
    // La cancelación reclama la salida aquí y no en el post-frame: en ese
    // frame también puede llegar el estado terminal del servidor.
    if (event == SearchEvent.cancelForInactivity && !_claimExit()) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (event) {
        case SearchEvent.suggestNewOffer:
          _showSuggestion();
        case SearchEvent.cancelForInactivity:
          _cancelForInactivity();
      }
    });
  }

  Future<void> _showSuggestion() async {
    // Con otro modal encima no se muestra y el VM lo reagenda solo: el plazo
    // de silencio no corre por un diálogo que el cliente nunca vio.
    if (_anyModalOpen) return;
    _suggestionOpen = true;
    var notifyMe = false;
    final future = showChangeOfferDialog(
      context,
      currentFare: _vm.fare,
      validate: _vm.validateFare,
      onNotifyMe: () => notifyMe = true,
    );
    _vm.suggestionShown();
    final value = await future;
    _suggestionOpen = false;
    // `null` también llega si lo cerró la cancelación por silencio.
    if (!mounted || _vm.ended || _exiting) return;
    _vm.suggestionAnswered();
    if (notifyMe) return _notifyMeLater();
    if (value == null) return;
    await _vm.changeFare.execute(value);
    if (mounted && _vm.changeFare.error) {
      _snack('No se pudo actualizar. Intenta de nuevo.');
    }
  }

  // ── Vista ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: palette.background,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      ),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          // Con un modal abierto, atrás cierra el modal y aquí no llega.
          if (didPop || _exiting || _vm.ended || _anyModalOpen) return;
          // Con "Avísame", volver no cancela: sigue buscando desde el inicio.
          if (_vm.notifyWhenFound) {
            _notifyMeLater();
          } else {
            _cancel();
          }
        },
        child: Scaffold(
          // El teclado de los modales no debe encoger el mapa de atrás.
          resizeToAvoidBottomInset: false,
          backgroundColor: palette.background,
          body: ListenableBuilder(
            listenable: _vm,
            builder: (context, _) => LayoutBuilder(
              builder: (context, constraints) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SafeArea(
                      bottom: false,
                      child: _Centered(
                        builder: (margin) => Padding(
                          padding: EdgeInsets.fromLTRB(
                            margin,
                            margin,
                            margin,
                            0,
                          ),
                          child: SizedBox.expand(
                            child: TripSearchMap(
                              pickup: _vm.pickup,
                              destination: _vm.destination,
                              route: _vm.route,
                              drivers: _vm.activeDrivers,
                              routeLoading: _vm.isLoadingRoute,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  // El panel mide su contenido; tope del 65% en pantallas
                  // muy bajas (ahí se desplaza por dentro).
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.65,
                    ),
                    child: _Panel(
                      child: (margin) => SearchStatusPanel(
                        vm: _vm,
                        exiting: _exiting,
                        margin: margin,
                        onEditOffer: _editOffer,
                        onChangeVehicle: _changeVehicle,
                        onNotifyMe: _notifyMeLater,
                        onCancel: _cancel,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Mismo ancho máximo y margen que el detalle de la solicitud: en tablet el
/// contenido no se estira de borde a borde.
const double _maxWidth = 640;

double _marginFor(double width) => (width * 0.04).clamp(12.0, 24.0);

class _Centered extends StatelessWidget {
  const _Centered({required this.builder});

  final Widget Function(double margin) builder;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _maxWidth),
      child: LayoutBuilder(
        builder: (context, c) => builder(_marginFor(c.maxWidth)),
      ),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget Function(double margin) child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      // `viewPadding` y no `SafeArea`: con el teclado abierto (modal de
      // editar oferta) el `padding` de abajo pasa a 0, el panel se encogía
      // y el mapa de atrás cambiaba de tamaño.
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: LayoutBuilder(
              builder: (context, c) {
                final margin = _marginFor(c.maxWidth);
                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(margin, 20, margin, margin),
                  child: child(margin),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
