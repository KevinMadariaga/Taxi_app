import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/core/widgets/cancel_trip_sheet.dart';
import 'package:taxi_app/ui/core/widgets/payment_method_sheet.dart';
import 'package:taxi_app/ui/core/widgets/sos_button.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';
import 'package:taxi_app/ui/core/widgets/waiting_sheet.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/ui/trip_chat/widgets/chat_shortcut.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

import 'client_trip_card.dart';
import 'driver_report_screen.dart';
import 'trip_help_sheet.dart';
import 'trip_status_screen.dart';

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
    with WidgetsBindingObserver, WaitingSheetHost, TripChatHost {
  late final ClientTripViewModel _vm;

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
      penalties: context.read(),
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
    syncWaitingSheet(
      visible: _vm.waitingVisible,
      listenable: Listenable.merge([_vm, _vm.waitingSeconds]),
      builder: (_) => WaitingSheet(
        title: 'El conductor está afuera',
        message: _vm.canExtendWait
            ? 'Confirma que vas en camino antes de que se acabe el tiempo.'
            : 'Ya pediste más tiempo. Si necesitas más, escríbele al '
                  'conductor.',
        action: 'Voy en camino',
        secondsLeft: _vm.waitingSeconds.value,
        loading: _vm.confirmOnMyWay.running,
        error: _vm.confirmOnMyWay.error
            ? 'No se pudo confirmar. Revisa tu conexión e intenta de nuevo.'
            : _vm.extendWait.error
            ? 'No se pudo dar más tiempo. Revisa tu conexión e intenta de '
                  'nuevo.'
            : null,
        onMoreTime: _vm.canExtendWait ? _vm.extendWait.execute : null,
        moreTime: 'Necesito 3 minutos más',
        moreTimeLoading: _vm.extendWait.running,
        chat: ChatShortcut(chat: _vm.chat, onTap: _openChat),
        onAction: _vm.confirmOnMyWay.execute,
      ),
    );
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

  /// Con el pasajero a bordo: motivo → aviso de la penalización → cancelar.
  Future<void> _cancel() async {
    final onBoard = _vm.onBoard;
    String? reason;
    if (onBoard) {
      reason = await showCancelReasonSheet(context, clientOnBoardCancelReasons);
      if (reason == null || !mounted) return;
    }
    final penalty = _vm.cancelHasPenalty(reason)
        ? await _vm.onBoardCancel()
        : null;
    if (!mounted) return;
    final confirmed = await confirmCancelTrip(
      context,
      message: [
        'Le avisaremos al conductor que cancelaste el viaje.',
        if (penalty != null) onBoardCancelNotice(penalty, forDriver: false),
      ].join('\n\n'),
    );
    // Con el diálogo abierto pudo subirse (y no vio la penalización) o
    // terminar el viaje.
    if (!confirmed || _vm.onBoard != onBoard || _vm.shouldExit) return;
    await _vm.cancel.execute(reason);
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

  void _openChat() => openTripChat(_vm.chat);

  void _openDetails() {
    showTripDetailsSheet(
      context,
      listenable: _vm,
      builder: (_) => TripDetailsSheet(trip: _vm.trip),
    );
  }

  Future<void> _changePayment() async {
    final current = _vm.trip?.paymentMethod ?? '';
    final method = await showPaymentMethodSheet(context, selected: current);
    if (method == null || !mounted || method == current) return;
    await _vm.changePayment.execute(method);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _vm.changePayment.error
              ? 'No se pudo cambiar el método de pago. Revisa tu conexión e '
                    'intenta de nuevo.'
              : 'Método de pago actualizado',
        ),
      ),
    );
  }

  Future<void> _openHelp() async {
    final option = await showTripHelpSheet(context);
    if (option == null || !mounted) return;
    void push(Widget screen) => Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => screen));
    switch (option) {
      case TripHelpOption.status:
        push(TripStatusScreen(vm: _vm));
      case TripHelpOption.payment:
        await _changePayment();
      case TripHelpOption.driverProblem:
        push(
          DriverReportScreen(
            tripId: widget.tripId,
            clientId: widget.currentUserId,
            driverName: _vm.driverName,
          ),
        );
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
                      // Sin ruta aún no hay rumbo: mira hacia el objetivo.
                      heading: _vm.remainingRoute.value.isEmpty
                          ? null
                          : _vm.driverHeading.value,
                      target: target,
                      targetIsDestination: _vm.onBoard,
                      centerTarget: !_vm.onBoard,
                      route: _vm.remainingRoute.value,
                      isMoto: _vm.trip?.isMoto ?? false,
                      vehicle3d: true,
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
