import 'dart:async';

import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/viaje_cliente/dominio/casos_uso/cancelar_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/dominio/casos_uso/confirmar_voy_en_camino_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/viewmodels/viaje_cliente_viewmodel.dart';
import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/widgets/trip_info_card/trip_info_card.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/datos/fuentes/ruta_datasource.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/actualizar_estado_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/dominio/casos_uso/watch_viaje_usecase.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/datos/repositorios/viaje_repository_impl.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/utils/trip_card_metrics.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/vistas/chat_screen.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/datos/repositorios/codigo_verificacion_repository_impl.dart';
import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/services/fcm_service.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/ride_button_styles.dart';
import 'package:taxi_app/core/helpers/session_helper.dart';
import 'package:taxi_app/core/services/route_cache_service.dart';
import 'package:taxi_app/features/trip_tracking_cliente/widgets/panic_button_fab.dart';
import 'package:taxi_app/features/trip_tracking_cliente/widgets/trip_details_sheet.dart';
import 'package:taxi_app/features/trip_tracking_cliente/widgets/waiting_driver_modal.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/widgets/intermediate_transition_view.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/core/widgets/trip_map.dart';

/// LA pantalla del cliente: reemplaza `TripTrackingScreen`
/// (`asignado`→`en camino`) y `RutaClienteDestinoView`
/// (`en ruta`→`completado`), un solo mapa/tracking continuo para todo el
/// viaje.
class ViajeClienteScreen extends StatefulWidget {
  const ViajeClienteScreen({
    super.key,
    required this.viajeId,
    required this.currentUserId,
  });

  final String viajeId;
  final String currentUserId;

  @override
  State<ViajeClienteScreen> createState() => _ViajeClienteScreenState();
}

class _ViajeClienteScreenState extends State<ViajeClienteScreen>
    with WidgetsBindingObserver {
  late final ViajeClienteViewModel _vm;

  /// Dueña del stream del código, que la tarjeta solo pinta. Ya no hace
  /// falta un ajuste de alto por el banner: la tarjeta mide su contenido, así
  /// que al aparecer el código crece sola y el mapa cede ese alto.
  final _codigoRepository = CodigoVerificacionRepositoryImpl();
  StreamSubscription<CodigoVerificacionEntity?>? _codigoSub;
  CodigoVerificacionEntity? _codigo;

  bool _waitingSheetVisible = false;
  bool _hasNavigatedAway = false;

  /// Ruta de la modal de espera — para poder cerrarla sin arriesgar un pop
  /// sobre la pantalla del viaje (ver [_cerrarWaitingSheet]).
  ModalRoute<void>? _waitingSheetRoute;

  String? _estadoAnterior;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final viajeRepository = ViajeRepositoryImpl();

    _vm = ViajeClienteViewModel(
      viajeId: widget.viajeId,
      clienteId: widget.currentUserId,
      watchViaje: WatchViajeUseCase(viajeRepository),
      confirmarVoyEnCamino: ConfirmarVoyEnCaminoUseCase(
        ActualizarEstadoViajeUseCase(viajeRepository),
      ),
      cancelarViaje: CancelarViajeUseCase(viajeRepository),
      rutaDatasource: RutaDatasource(),
    );
    _vm.addListener(_onVmChanged);
    _vm.init();

    SessionHelper.setActiveSolicitudScreen('viaje_cliente');
    // Con esta pantalla montada, sus listeners avisan en tiempo real: el
    // handler de FCM en primer plano se hace a un lado para no duplicar.
    FcmService.instance.registrarPantallaDeViaje(widget.viajeId);
    _codigoSub = _codigoRepository.watchCodigo(widget.viajeId).listen((codigo) {
      if (!mounted) return;
      // Cambia el reparto de alto tarjeta/mapa, así que necesita rebuild.
      setState(() => _codigo = codigo);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FcmService.instance.limpiarPantallaDeViaje(widget.viajeId);
    _codigoSub?.cancel();
    _vm.removeListener(_onVmChanged);
    _vm.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.paused) {
      _vm.pauseMovimientoConductor();
      return;
    }
    if (state == AppLifecycleState.resumed) {
      _vm.resumeMovimientoConductor();
    }
  }

  void _onVmChanged() {
    _persistOrClearSession();
    _handleWaitingModal();
    _handleSalida();
    _detectarInicioDeRuta();
  }

  /// Solo en vivo: al reabrir la app con el viaje ya en ruta no hay nada que
  /// anunciar.
  void _detectarInicioDeRuta() {
    final estado = _vm.viaje?.estado;
    if (estado == null || estado == _estadoAnterior) return;
    final anterior = _estadoAnterior;
    _estadoAnterior = estado;
    if (estado != SolicitudEstado.enRuta || anterior == null) return;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _avisarRumboAlDestino(),
    );
  }

  /// El conductor validó el código: mismo aviso que ve él, para que el
  /// pasajero sepa que ya van hacia su destino.
  bool _avisoRumboDestinoMostrado = false;

  Future<void> _avisarRumboAlDestino() async {
    if (!mounted || _avisoRumboDestinoMostrado) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _avisoRumboDestinoMostrado = true;
    final destino = _vm.viaje?.destino.direccion.trim() ?? '';
    await showIntermediateTransitionOverlay(
      context: context,
      delay: const Duration(milliseconds: 2200),
      title: 'Código correcto',
      subtitle: destino.isEmpty
          ? 'Vamos hacia tu destino'
          : 'Vamos hacia tu destino:\n$destino',
      icon: Icons.route_rounded,
    );
  }

  void _persistOrClearSession() {
    final estado = _vm.viaje?.estado;
    if (estado == null) return;

    if (SolicitudEstado.isSesionActiva(estado)) {
      RouteCacheService.saveForSolicitud(
        RouteCacheData(
          solicitudId: widget.viajeId,
          role: 'cliente',
          conductorName: _vm.conductorNombre,
          conductorPhotoUrl: _vm.conductorFotoUrl,
          conductorPlate: _vm.placaVehiculo,
          conductorVehiclePhotoUrl: _vm.vehiculoFotoUrl,
        ),
      );
    } else if (SolicitudEstado.isTerminal(estado)) {
      SessionHelper.clearActiveSolicitud();
      SessionHelper.clearActiveSolicitudScreen();
      RouteCacheService.clearSolicitud(widget.viajeId);
    }
  }

  void _handleWaitingModal() {
    if (_vm.waitingModalVisible && !_waitingSheetVisible) {
      _waitingSheetVisible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        showModalBottomSheet<void>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          useRootNavigator: true,
          backgroundColor: Colors.transparent,
          builder: (sheetContext) {
            _waitingSheetRoute = ModalRoute.of(sheetContext);
            return AnimatedBuilder(
              animation: _vm,
              builder: (context, _) {
                return WaitingDriverModal(
                  remainingSeconds: _vm.waitingRemainingSeconds,
                  isUpdating: _vm.isConfirmingVoyEnCamino,
                  onVoyEnCamino: () async {
                    await _vm.confirmarVoyEnCamino();
                    _cerrarWaitingSheet();
                  },
                );
              },
            );
          },
        ).whenComplete(() {
          _waitingSheetVisible = false;
          _waitingSheetRoute = null;
        });
      });
      return;
    }

    if (!_vm.waitingModalVisible && _waitingSheetVisible) {
      _cerrarWaitingSheet();
    }
  }

  /// Cierra la modal de espera SOLO si su ruta sigue arriba.
  ///
  /// Antes había dos caminos que la cerraban —el `pop()` del propio botón
  /// "Voy en camino" y el `maybePop()` de acá— y los dos se disparaban con el
  /// mismo cambio de estado: `confirmarVoyEnCamino()` cierra la modal en el
  /// viewmodel, eso notifica, y el listener popeaba el sheet ANTES de que
  /// volviera el `await` del botón. El segundo pop ya no encontraba el sheet y
  /// se llevaba puesta la pantalla del viaje: el cliente terminaba de vuelta
  /// en el detalle de la solicitud. Comparando contra la ruta guardada, el
  /// pop sobrante no hace nada.
  void _cerrarWaitingSheet() {
    final route = _waitingSheetRoute;
    _waitingSheetVisible = false;
    _waitingSheetRoute = null;
    if (!mounted || route == null || !route.isCurrent) return;
    Navigator.of(context, rootNavigator: true).pop();
  }

  void _handleSalida() {
    if (!_vm.debeSalir || _hasNavigatedAway) return;
    _hasNavigatedAway = true;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final estado = _vm.viaje?.estado;
      if (estado == SolicitudEstado.completado) {
        await navigateWithIntermediateLoader(
          context: context,
          nextRouteName: RutasApp.resumenCliente,
          nextArguments: {'solicitudId': widget.viajeId},
          title: 'Viaje finalizado',
          subtitle: 'Preparando el resumen de tu viaje...',
          icon: Icons.flag_rounded,
          accentColor: AppColores.success,
          clearStackOnNext: true,
        );
        return;
      }

      await navigateWithIntermediateLoader(
        context: context,
        nextRouteName: RutasApp.clienteInicio,
        title: 'Solicitud cancelada',
        subtitle: estado == SolicitudEstado.sinRespuesta
            ? 'El conductor no recibió confirmación a tiempo.'
            : 'El servicio fue cancelado.',
        icon: Icons.close_rounded,
        accentColor: AppColores.error,
        drawCheck: false,
        clearStackOnNext: true,
      );
    });
  }

  void _openChat() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          viajeId: widget.viajeId,
          currentUserId: widget.currentUserId,
          otherPartyLabel: 'conductor',
          // El controller del VM ya está bindeado a este viaje; crear otro
          // duplicaba el listener y la notificación de cada mensaje.
          controller: _vm.chat,
        ),
      ),
    );
  }

  void _openDetails() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => TripDetailsSheet(
        tituloPersona: 'Conductor',
        nombrePersona: _vm.conductorNombre,
        fotoPersona: _vm.conductorFotoUrl,
        calificacion: _vm.viaje?.conductor.calificacion ?? 0,
        totalCalificaciones: _vm.viaje?.conductor.totalCalificaciones ?? 0,
        fotoVehiculo: _vm.vehiculoFotoUrl,
        placa: _vm.placaVehiculo,
        descripcionVehiculo: _vm.descripcionVehiculo,
        direccionRecoger: _vm.viaje?.cliente.direccion ?? '',
        direccionDestino: _vm.viaje?.destino.direccion ?? '',
        valorServicio: _vm.viaje?.valorServicio ?? 0,
        metodoPago: _vm.viaje?.metodoPago ?? '',
      ),
    );
  }

  /// Mismas 4 opciones que el `_MenuAyudaSheet` legacy de
  /// `trip_tracking_screen.dart` (estado de la solicitud, método de pago,
  /// problemas con el conductor, cancelar) — reutiliza las mismas rutas
  /// nombradas (`RutasApp.ayuda*`), más "Ver detalles" que no estaba en el
  /// menú original pero es una entrada rápida útil acá.
  void _openAyuda() {
    showModalBottomSheet(
      context: context,
      backgroundColor: context.palette.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                color: context.palette.grey300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            ListTile(
              leading: Icon(
                Icons.help_outline,
                color: context.palette.textPrimary,
              ),
              title: const Text('¿Cuál es el estado de mi solicitud?'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).pushNamed(
                  RutasApp.ayudaEstadoSolicitud,
                  arguments: {'solicitudId': widget.viajeId},
                );
              },
            ),
            ListTile(
              leading: Icon(
                Icons.payments_outlined,
                color: context.palette.textPrimary,
              ),
              title: const Text('Revisar o modificar mi pago'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).pushNamed(
                  RutasApp.ayudaMetodoPago,
                  arguments: {
                    'solicitudId': widget.viajeId,
                    'metodoActual': _vm.viaje?.metodoPago ?? '',
                  },
                );
              },
            ),
            ListTile(
              leading: Icon(
                Icons.report_problem_outlined,
                color: context.palette.textPrimary,
              ),
              title: const Text('Problemas con el conductor'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(sheetContext).pop();
                Navigator.of(context).pushNamed(
                  RutasApp.ayudaProblemasConductor,
                  arguments: {
                    'solicitudId': widget.viajeId,
                    'nombreConductor': _vm.conductorNombre,
                  },
                );
              },
            ),
            ListTile(
              leading: Icon(
                Icons.info_outline,
                color: context.palette.textPrimary,
              ),
              title: const Text('Ver detalles del viaje'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _openDetails();
              },
            ),
            // Una vez recogido (`en ruta`) el viaje ya no se puede cancelar
            // desde acá — por diseño del negocio, con el pasajero a bordo.
            if (_vm.viaje?.estado != SolicitudEstado.enRuta) ...[
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                  Icons.close_rounded,
                  color: context.palette.errorText,
                ),
                title: Text(
                  'Cancelar viaje',
                  style: TextStyle(color: context.palette.errorText),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _onCancelar();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _onCancelar() async {
    // Cinturón y tirantes: la regla de negocio vive acá, no solo en la
    // visibilidad del tile de Ayuda — cualquier otro camino que llegue a
    // `onCancel` (p. ej. `TripInfoCard.onCancel`) queda cubierto igual.
    if (_vm.viaje?.estado == SolicitudEstado.enRuta) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Cancelar solicitud?'),
        content: const Text('Se cancelará el viaje con este conductor.'),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          Row(
            children: [
              Expanded(
                child: RideSecondaryButton(
                  text: 'No',
                  onPressed: () => Navigator.of(ctx).pop(false),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: dangerButtonStyle,
                    child: const Text(
                      'Sí, cancelar',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (confirmar == true) {
      await _vm.cancelarViaje();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        // `cardBackground`, no `background`: lo único que se ve de este
        // color es la franja bajo la barra de estado (el `SafeArea` de más
        // abajo la reserva, y el mapa se queda con todo el resto). Con
        // `background` esa franja quedaba de un color distinto al de
        // `TripInfoCard`, que arranca justo debajo — se leía como una banda
        // suelta arriba de la tarjeta.
        backgroundColor: context.palette.cardBackground,
        body: SafeArea(
          // El margen de abajo lo maneja el mapa, para llegar hasta el borde.
          bottom: false,
          child: Column(
            children: [
              // La tarjeta mide lo que su contenido, con un techo para que en
              // un teléfono muy bajo no se coma el mapa (ahí sí desliza).
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      MediaQuery.sizeOf(context).height *
                      TripCardMetrics.of(context).alturaMaximaFactor,
                ),
                child: SingleChildScrollView(
                  child: TripInfoCard(
                    vm: _vm,
                    onChat: _openChat,
                    onDetails: _openDetails,
                    onHelp: _openAyuda,
                    onCancel: _onCancelar,
                    codigoVerificacion: _codigo,
                  ),
                ),
              ),
              Expanded(
                // Solo el mapa se redibuja con cada paso del conductor.
                child: AnimatedBuilder(
                  animation: Listenable.merge([
                    _vm,
                    _vm.conductorPositionNotifier,
                    _vm.conductorHeadingNotifier,
                    _vm.routePointsNotifier,
                  ]),
                  builder: (context, _) {
                    final objetivo = _vm.objetivoActual;
                    return Stack(
                      children: [
                        Positioned.fill(
                          child: objetivo == null
                              ? ColoredBox(color: context.palette.grey100)
                              : TripMap(
                                  vehicle: _vm.conductorPositionNotifier.value,
                                  heading: _vm.conductorHeadingNotifier.value,
                                  target: objetivo,
                                  targetIsDestination:
                                      _vm.viaje?.estado ==
                                      SolicitudEstado.enRuta,
                                  route: _vm.routePointsNotifier.value,
                                  isMoto: _vm.isMoto,
                                ),
                        ),
                        if (_vm.isLoading)
                          const Positioned.fill(child: TripMapLoading()),
                        Positioned(
                          left: 12,
                          bottom: 12 + MediaQuery.viewPaddingOf(context).bottom,
                          child: const PanicButtonFab(),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
