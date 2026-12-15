import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/ui/core/widgets/sos_button.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';
import 'package:taxi_app/ui/core/widgets/waiting_sheet.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

import 'client_trip_card.dart';
import 'trip_help_sheet.dart';

/// El viaje en curso del cliente, de `asignado` a `completado`.
class ClientTripScreen extends StatefulWidget {
  const ClientTripScreen({
    super.key,
    required this.tripId,
    required this.currentUserId,
  });

  final String tripId;
  final String currentUserId;

  @override
  State<ClientTripScreen> createState() => _ClientTripScreenState();
}

class _ClientTripScreenState extends State<ClientTripScreen>
    with WidgetsBindingObserver {
  late final ClientTripViewModel _vm;

  bool _waitingShown = false;
  ModalRoute<void>? _waitingRoute;
  bool _leaving = false;
  String? _lastStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm = ClientTripViewModel(
      tripId: widget.tripId,
      trips: context.read(),
      routes: context.read(),
      cache: context.read(),
      alerts: context.read(),
      externalApps: context.read(),
      chat: TripChatViewModel(
        tripId: widget.tripId,
        currentUserId: widget.currentUserId,
        otherPartyLabel: 'conductor',
        chats: context.read(),
        alerts: context.read(),
      ),
    );
    _vm.addListener(_onChanged);
    _vm.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.removeListener(_onChanged);
    _vm.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _vm.onPaused();
    if (state == AppLifecycleState.resumed) _vm.onResumed();
  }

  void _onChanged() {
    _syncWaitingSheet();
    if (_vm.shouldExit && !_leaving) {
      _leaving = true;
      _afterFrame(_leave);
    }

    final status = _vm.status;
    if (status == _lastStatus) return;
    // Solo en vivo: al reabrir la app con el viaje ya en ruta no hay nada que
    // anunciar.
    if (_vm.onBoard && _lastStatus != null) _afterFrame(_announceRide);
    _lastStatus = status;
  }

  void _afterFrame(VoidCallback action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) action();
      });

  /// El conductor validó el código: mismo aviso que ve él.
  void _announceRide() {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final destination = _vm.trip?.destinationAddress.trim() ?? '';
    showIntermediateTransitionOverlay(
      context: context,
      delay: const Duration(milliseconds: 2200),
      title: 'Código correcto',
      subtitle: destination.isEmpty
          ? 'Vamos hacia tu destino'
          : 'Vamos hacia tu destino:\n$destination',
      icon: Icons.route_rounded,
    );
  }

  // ── El conductor está afuera ───────────────────────────────────────────

  void _syncWaitingSheet() {
    if (_vm.waitingVisible == _waitingShown) return;
    if (!_vm.waitingVisible) return _closeWaitingSheet();
    _waitingShown = true;
    _afterFrame(() {
      if (!_waitingShown) return;
      showModalBottomSheet<void>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          _waitingRoute = ModalRoute.of(sheetContext);
          return ListenableBuilder(
            listenable: Listenable.merge([_vm, _vm.waitingSeconds]),
            builder: (_, _) => WaitingSheet(
              title: 'El conductor está afuera',
              message: 'Tienes 3 minutos para confirmar.',
              action: 'Voy en camino',
              secondsLeft: _vm.waitingSeconds.value,
              loading: _vm.confirmOnMyWay.running,
              error: _vm.confirmOnMyWay.error
                  ? 'No se pudo confirmar. Revisa tu conexión e intenta de '
                        'nuevo.'
                  : null,
              onAction: _vm.confirmOnMyWay.execute,
            ),
          );
        },
      ).whenComplete(() {
        _waitingShown = false;
        _waitingRoute = null;
      });
    });
  }

  /// Solo cierra si la hoja sigue arriba: un `pop` de más se lleva la pantalla
  /// del viaje.
  void _closeWaitingSheet() {
    final route = _waitingRoute;
    _waitingShown = false;
    _waitingRoute = null;
    if (!mounted || route == null || !route.isCurrent) return;
    Navigator.of(context, rootNavigator: true).pop();
  }

  // ── Salida ─────────────────────────────────────────────────────────────

  void _leave() {
    if (_vm.status == SolicitudEstado.completado) {
      navigateWithIntermediateLoader(
        context: context,
        nextRouteName: RutasApp.resumenCliente,
        nextArguments: {'solicitudId': widget.tripId},
        title: 'Viaje finalizado',
        subtitle: 'Preparando el resumen de tu viaje...',
        icon: Icons.flag_rounded,
        accentColor: AppColores.success,
        clearStackOnNext: true,
      );
      return;
    }
    navigateWithIntermediateLoader(
      context: context,
      nextRouteName: RutasApp.clienteInicio,
      title: 'Solicitud cancelada',
      subtitle: _vm.status == SolicitudEstado.sinRespuesta
          ? 'El conductor no recibió confirmación a tiempo.'
          : 'El servicio fue cancelado.',
      icon: Icons.close_rounded,
      accentColor: AppColores.error,
      drawCheck: false,
      clearStackOnNext: true,
    );
  }

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar solicitud?', textAlign: TextAlign.center),
        content: const Text(
          'Se cancelará el viaje con este conductor.',
          textAlign: TextAlign.center,
        ),
        actions: [
          DialogActions(
            danger: true,
            cancel: 'No',
            action: 'Sí, cancelar',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    // Con el pasajero ya a bordo no se cancela: pudo subirse con el diálogo
    // abierto.
    if (confirmed != true || _vm.onBoard) return;
    await _vm.cancel.execute();
    if (!mounted || !_vm.cancel.error) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'No se pudo cancelar el viaje. Revisa tu conexión e intenta de '
          'nuevo.',
        ),
      ),
    );
  }

  // ── Hoja de abajo ──────────────────────────────────────────────────────

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => TripChatScreen(
          tripId: widget.tripId,
          currentUserId: widget.currentUserId,
          otherPartyLabel: 'conductor',
          viewModel: _vm.chat,
        ),
      ),
    );
  }

  void _openDetails() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => TripDetailsSheet(trip: _vm.trip),
    );
  }

  Future<void> _openHelp() async {
    final option = await showTripHelpSheet(context, canCancel: !_vm.onBoard);
    if (option == null || !mounted) return;
    void push(String route, [Map<String, dynamic> extra = const {}]) =>
        Navigator.of(
          context,
        ).pushNamed(route, arguments: {'solicitudId': widget.tripId, ...extra});
    switch (option) {
      case TripHelpOption.status:
        push(RutasApp.ayudaEstadoSolicitud);
      case TripHelpOption.payment:
        push(RutasApp.ayudaMetodoPago, {
          'metodoActual': _vm.trip?.paymentMethod ?? '',
        });
      case TripHelpOption.driverProblem:
        push(RutasApp.ayudaProblemasConductor, {
          'nombreConductor': _vm.driverName,
        });
      case TripHelpOption.details:
        _openDetails();
      case TripHelpOption.cancel:
        await _cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: context.palette.background,
        resizeToAvoidBottomInset: false,
        body: TripLayout(
          emergency: SosButton(onCall: _vm.callEmergency),
          status: ClientTripStatus(vm: _vm),
          sheet: ClientTripCard(vm: _vm, onChat: _openChat, onHelp: _openHelp),
          // Solo el mapa se redibuja con cada paso del conductor.
          map: (context, covered) => AnimatedBuilder(
            animation: Listenable.merge([
              _vm,
              _vm.driverPosition,
              _vm.driverHeading,
              _vm.remainingRoute,
            ]),
            builder: (context, _) {
              final target = _vm.target;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (target == null)
                    ColoredBox(color: context.palette.grey100)
                  else
                    TripMap(
                      vehicle: _vm.driverPosition.value,
                      heading: _vm.driverHeading.value,
                      target: target,
                      targetIsDestination: _vm.onBoard,
                      route: _vm.remainingRoute.value,
                      isMoto: _vm.trip?.isMoto ?? false,
                      covered: covered,
                    ),
                  if (_vm.loading) const TripMapLoading(),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
