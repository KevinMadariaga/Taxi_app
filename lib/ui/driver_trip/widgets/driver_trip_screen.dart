import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/ui/core/widgets/cancel_trip_sheet.dart';
import 'package:taxi_app/ui/core/widgets/sos_button.dart';
import 'package:taxi_app/ui/core/widgets/trip_details_sheet.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';
import 'package:taxi_app/ui/core/widgets/waiting_sheet.dart';
import 'package:taxi_app/ui/driver_trip/view_models/driver_trip_view_model.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/ui/trip_chat/widgets/chat_shortcut.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';

import 'driver_trip_card.dart';
import 'pickup_code_sheet.dart';
import 'trip_confirm_sheets.dart';

/// El viaje en curso del conductor, de `asignado` a `completado`.
class DriverTripScreen extends StatefulWidget {
  const DriverTripScreen({super.key, required this.tripId});

  final String tripId;

  @override
  State<DriverTripScreen> createState() => _DriverTripScreenState();
}

class _DriverTripScreenState extends State<DriverTripScreen>
    with WidgetsBindingObserver, WaitingSheetHost, TripChatHost {
  late final DriverTripViewModel _vm;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final driverId = context.read<AuthRepository>().currentUserId ?? '';
    _vm = DriverTripViewModel(
      tripId: widget.tripId,
      driverId: driverId,
      trips: context.read(),
      routes: context.read(),
      users: context.read(),
      tracking: context.read(),
      cache: context.read(),
      alerts: context.read(),
      externalApps: context.read(),
      pauses: context.read(),
      penalties: context.read(),
      chat: TripChatViewModel(
        tripId: widget.tripId,
        currentUserId: driverId,
        otherPartyLabel: 'cliente',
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

  // Solo `paused` es salir de la app: en iOS bajar el Centro de Control ya
  // manda `inactive`.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _vm.onPaused();
    if (state == AppLifecycleState.resumed) _vm.onResumed();
  }

  void _onChanged() {
    syncWaitingSheet(
      visible: _vm.wait.visible,
      listenable: _vm,
      builder: (_) => WaitingSheet(
        title: 'En espera del cliente',
        message: _vm.wait.clientReady
            ? 'Cliente confirmado. Ya puedes iniciar la ruta.'
            : _vm.trip?.clientExtendedWait == true
            ? 'El cliente pidió más tiempo. Esperando que confirme que va en '
                  'camino.'
            : 'Esperando que el cliente confirme que va en camino.',
        action: 'Comenzar ruta',
        secondsLeft: _vm.wait.clientReady ? null : _vm.wait.secondsLeft,
        loading: _vm.busy,
        onAction: _vm.wait.clientReady ? _enterCode : null,
        onMoreTime: _vm.wait.clientReady ? null : _vm.extendWait.execute,
        moreTimeLoading: _vm.extendWait.running,
        error: !_vm.wait.clientReady && _vm.extendWait.error
            ? 'No se pudo dar más tiempo. Revisa tu conexión e intenta de '
                  'nuevo.'
            : null,
        chat: ChatShortcut(chat: _vm.chat, onTap: _openChat),
      ),
    );

    final error = _vm.takeError();
    if (error != null) {
      _afterFrame(
        () => ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error),
            backgroundColor: AppColores.error,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        ),
      );
    }
    final payment = _vm.takePaymentChange();
    if (payment != null) {
      _afterFrame(
        () => ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'El cliente cambió el método de pago a "$payment".',
              // Texto oscuro: blanco sobre el ámbar queda en 1.8:1.
              style: const TextStyle(color: AppColores.ink900),
            ),
            backgroundColor: AppColores.primary,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
          ),
        ),
      );
    }
    if (_vm.shouldExit && !_leaving) {
      _leaving = true;
      _afterFrame(_leave);
    }
  }

  void _afterFrame(VoidCallback action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) action();
      });

  void _leave() {
    if (_vm.status == SolicitudEstado.completado) {
      navigateWithIntermediateLoader(
        context: context,
        nextRouteName: RutasApp.resumenConductor,
        nextArguments: {'solicitudId': widget.tripId},
        title: 'Viaje finalizado',
        subtitle: 'Preparando el resumen del viaje...',
        icon: Icons.flag_rounded,
        accentColor: AppColores.success,
        clearStackOnNext: true,
      );
      return;
    }
    navigateWithIntermediateLoader(
      context: context,
      nextRouteName: RutasApp.conductorInicio,
      title: 'Solicitud cancelada',
      subtitle: _vm.exitMessage ?? 'El servicio fue cancelado.',
      icon: Icons.close_rounded,
      accentColor: AppColores.error,
      drawCheck: false,
      clearStackOnNext: true,
    );
  }

  Future<void> _enterCode() async {
    // Primero se retira la espera: si no, el siguiente cambio la reabre encima
    // del código.
    _vm.wait.openCode();
    closeWaitingSheet();
    bool? validated;
    try {
      validated = await showPickupCodeSheet(
        context,
        onValidate: _vm.validateCode,
        chat: ChatShortcut(chat: _vm.chat, onTap: _openChat),
      );
    } finally {
      _vm.codeClosed(validated: validated == true);
    }
    if (validated != true || !mounted) return;
    final destination = _vm.trip?.destinationAddress.trim() ?? '';
    await showIntermediateTransitionOverlay(
      context: context,
      delay: const Duration(milliseconds: 2200),
      title: 'Código correcto',
      subtitle: destination.isEmpty
          ? 'Vamos hacia el destino del cliente'
          : 'Vamos hacia el destino del cliente:\n$destination',
      icon: Icons.route_rounded,
    );
  }

  Future<void> _arrive() async {
    if (await showArrivalSheet(context) == true && mounted) {
      await _vm.reportArrival.execute();
    }
  }

  Future<void> _finish() async {
    if (!_vm.isAtDestination) {
      await _vm.refreshPosition();
      if (!mounted || _vm.shouldExit) return;
    }
    if (!_vm.isAtDestination) {
      final reason = await showFinishElsewhereSheet(
        context,
        meters: _vm.metersToTarget,
        fare: _vm.trip?.fare ?? 0,
        method: _vm.trip?.paymentMethod ?? '',
        adjustment: _vm.trip?.fareAdjustment ?? 0,
      );
      if (reason != null && mounted) {
        await _vm.finish.execute((reason: reason, meters: _vm.metersToTarget));
      }
      return;
    }
    final confirmed = await showFinishSheet(
      context,
      fare: _vm.trip?.fare ?? 0,
      method: _vm.trip?.paymentMethod ?? '',
      adjustment: _vm.trip?.fareAdjustment ?? 0,
    );
    if (confirmed == true && mounted) await _vm.finish.execute(null);
  }

  /// Motivo → confirmación → cancelar. La salida llega con el cambio de estado.
  Future<void> _cancel() async {
    final onBoard = _vm.onBoard;
    final reason = await showCancelReasonSheet(
      context,
      onBoard ? driverOnBoardCancelReasons : driverCancelReasons,
    );
    if (reason == null || !mounted) return;
    final warning = await _vm.cancelWarning();
    final penalty = _vm.cancelHasPenalty(reason)
        ? await _vm.onBoardCancel()
        : null;
    if (!mounted) return;
    final confirmed = await confirmCancelTrip(
      context,
      message: [
        'Le avisaremos al cliente que cancelaste el viaje.',
        if (penalty != null) onBoardCancelNotice(penalty, forDriver: true),
        ?warning,
      ].join('\n\n'),
    );
    // Mientras elegía pudo subir el cliente (y no vio la penalización) o
    // terminar el viaje.
    if (confirmed && mounted && _vm.canStillCancel(wasOnBoard: onBoard)) {
      await _vm.cancel.execute(reason);
    }
  }

  void _openChat() => openTripChat(_vm.chat);

  void _openDetails() {
    showTripDetailsSheet(
      context,
      listenable: _vm,
      builder: (context) => TripDetailsSheet(
        trip: _vm.trip,
        forDriver: true,
        footer: !_vm.canCancel
            ? null
            : SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _vm.cancel.running
                      ? null
                      : () {
                          Navigator.pop(context);
                          _cancel();
                        },
                  icon: const Icon(Icons.close_rounded),
                  label: const Text(
                    'Cancelar viaje',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  style: dangerOutlinedStyle(context),
                ),
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: context.palette.background,
        // El teclado del código va sobre su hoja: el mapa no se encoge detrás.
        resizeToAvoidBottomInset: false,
        body: TripLayout(
          emergency: SosButton(onCall: _vm.callEmergency),
          status: DriverTripStatus(vm: _vm),
          sheet: DriverTripCard(
            vm: _vm,
            onChat: _openChat,
            onDetails: _openDetails,
            onArrival: _arrive,
            onEnterCode: _enterCode,
            onFinish: _finish,
          ),
          map: (context, covered) => AnimatedBuilder(
            animation: _vm,
            builder: (context, _) {
              final target = _vm.mapTarget;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (target == null)
                    ColoredBox(color: context.palette.grey100)
                  else
                    TripMap(
                      vehicle: _vm.driverPosition,
                      heading: _vm.leg.route.isEmpty ? null : _vm.leg.heading,
                      target: target,
                      targetIsDestination: _vm.onBoard && _vm.target != null,
                      route: _vm.leg.route,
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
