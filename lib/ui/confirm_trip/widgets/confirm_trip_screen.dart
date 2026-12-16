import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;

import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/transicion_pagina.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/ui/location_search/widgets/location_search_screen.dart';

import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'confirm_trip_submit_bar.dart';
import 'route_map_card.dart';
import 'route_stops_card.dart';
import 'trip_options_row.dart';

/// "Detalle de la solicitud": ruta en el mapa, recogida y destino
/// editables, pago, nota y "Buscar conductor".
class ConfirmTripScreen extends StatefulWidget {
  const ConfirmTripScreen({
    super.key,
    required this.origin,
    required this.destination,
    this.vehicle,
  });

  final LocationModel origin;
  final LocationModel destination;

  /// Vehículo ya elegido en el inicio ("Elige tu vehículo", "Servicios"):
  /// "Buscar conductor" no lo vuelve a preguntar. `null` = se elige aquí.
  final VehicleType? vehicle;

  @override
  State<ConfirmTripScreen> createState() => _ConfirmTripScreenState();
}

class _ConfirmTripScreenState extends State<ConfirmTripScreen>
    with WidgetsBindingObserver {
  late final ConfirmTripViewModel _vm = ConfirmTripViewModel(
    origin: widget.origin,
    destination: widget.destination,
    vehicle: widget.vehicle ?? VehicleType.carro,
    vehicleChosen: widget.vehicle != null,
    location: context.read(),
    routes: context.read(),
    createTrip: context.read(),
    penalties: context.read(),
    clientId: context.read<AuthRepository>().currentUserId,
  );
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vm.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Solo `paused` es segundo plano real: `inactive` también llega con la
    // cortina de notificaciones o un diálogo.
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (pausedAt != null &&
          _vm.shouldReloadOnResume(pausedAt, DateTime.now())) {
        _vm.load();
      }
    }
  }

  Future<void> _handleBackNavigation() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    if (!mounted) return;

    final navigator = Navigator.of(context);
    final popped = await navigator.maybePop();
    if (popped || !mounted) return;

    // Abierta sin nada debajo (viaje restaurado): vuelve al inicio.
    await navigator.pushReplacementNamed(RutasApp.clienteInicio);
  }

  /// Cambiar recogida o destino: texto, favoritos, mapa, pegar o recientes.
  Future<PlacePick?> _search({
    required LocationModel current,
    required String title,
    required String hint,
    required String mapTitle,
    bool destination = false,
  }) async {
    Coordinates coords(LocationModel l) =>
        Coordinates(l.position.latitude, l.position.longitude);
    final pick = await Navigator.of(context).push<PlacePick>(
      transicionSuave(
        LocationSearchScreen(
          title: title,
          searchHint: hint,
          mapTitle: mapTitle,
          currentLocation: coords(_vm.origin),
          mapStart: coords(current),
          rememberPicks: true,
          destinationLayout: destination,
        ),
      ),
    );
    return pick?.position == null ? null : pick;
  }

  static LatLng _latLng(Coordinates c) => LatLng(c.latitude, c.longitude);

  Future<void> _editOrigin() async {
    final pick = await _search(
      current: _vm.origin,
      title: '¿Dónde te recogemos?',
      hint: 'Buscar punto de recogida',
      mapTitle: 'Confirma el punto de recogida',
    );
    if (pick == null || !mounted) return;
    await _vm.setOrigin(_latLng(pick.position!), address: pick.address);
  }

  Future<void> _editDestination() async {
    final pick = await _search(
      current: _vm.destination,
      title: 'Cambia tu destino',
      hint: 'Tu destino',
      mapTitle: 'Confirma tu destino',
      destination: true,
    );
    if (pick == null || !mounted) return;
    await _vm.setDestination(_latLng(pick.position!), address: pick.address);
  }

  void _onCreated(String requestId) {
    Navigator.of(context).pushNamed(
      RutasApp.buscandoTaxi,
      arguments: {
        'solicitudId': requestId,
        'initialClientLocation': _vm.origin.position,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<ConfirmTripViewModel>.value(
      value: _vm,
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        extendBodyBehindAppBar: false,
        backgroundColor: context.palette.background,
        appBar: appBarNeutra(
          context,
          titulo: 'Detalle de la solicitud',
          leading: IconButton(
            tooltip: 'Atrás',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _handleBackNavigation,
          ),
        ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Expanded(child: _MapaSection()),
                // El panel toma el alto de su contenido y el mapa el resto:
                // con un porcentaje fijo de pantalla la información no
                // cabía completa en teléfonos chicos. Tope del 65% para
                // pantallas muy bajas (ahí el panel se desplaza por dentro).
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * 0.65,
                  ),
                  child: _BottomContent(
                    onEditOrigin: _editOrigin,
                    onEditDestination: _editDestination,
                    onCreated: _onCreated,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MapaSection extends StatelessWidget {
  const _MapaSection();

  /// Llena todo el alto que deja el panel. Mismo ancho máximo y mismo
  /// margen que el panel (arriba y a los lados), para que mapa y tarjetas
  /// queden alineados también en tablet.
  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _anchoMaximoPanel),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final margen = _margen(constraints.maxWidth);
            return Padding(
              padding: EdgeInsets.fromLTRB(margen, margen, margen, 0),
              child: const SizedBox.expand(child: RouteMapCard()),
            );
          },
        ),
      ),
    );
  }
}

/// Ancho a partir del cual el panel deja de crecer (tablet, horizontal).
const double _anchoMaximoPanel = 640;

/// Margen lateral compartido por el mapa y el panel.
double _margen(double ancho) => (ancho * 0.04).clamp(12.0, 24.0);

class _BottomContent extends StatelessWidget {
  const _BottomContent({
    required this.onEditOrigin,
    required this.onEditDestination,
    required this.onCreated,
  });

  final VoidCallback onEditOrigin;
  final VoidCallback onEditDestination;
  final ValueChanged<String> onCreated;

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<ConfirmTripViewModel>();

    final palette = context.palette;
    return Container(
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
      // `viewPadding` y no `SafeArea`: con el teclado abierto ("Elige tu
      // vehículo", nota) el `padding` de abajo pasa a 0, el panel se encogía
      // y el mapa de atrás cambiaba de tamaño.
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewPaddingOf(context).bottom,
        ),
        // En tablet el panel no se estira de borde a borde: los botones y
        // las tarjetas a 1000 px de ancho se leen mal.
        // `heightFactor: 1`: centra a lo ancho pero mide lo que su contenido.
        // Sin él, `Center` tomaba todo el alto permitido (65%) y dejaba un
        // hueco entre el mapa y la tarjeta de recogida.
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _anchoMaximoPanel),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final margen = _margen(constraints.maxWidth);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: palette.grey300,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    // Lo informativo se desplaza; la acción no: "Buscar
                    // conductor" queda siempre a la vista, abajo.
                    Flexible(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.symmetric(horizontal: margen),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            RouteStopsCard(
                              origen: vm.resolvingOriginAddress
                                  ? 'Buscando tu ubicación…'
                                  : (vm.originAddress ??
                                        vm.origin.title ??
                                        'Ubicación'),
                              destino:
                                  vm.destination.title ??
                                  vm.destination.subtitle ??
                                  'Destino',
                              onEditarOrigen: onEditOrigin,
                              onEditarDestino: onEditDestination,
                            ),
                            const SizedBox(height: 8),
                            const TripOptionsRow(),
                            if (vm.owesPenalty) ...[
                              const SizedBox(height: 8),
                              PenaltyNotice(
                                fare: int.tryParse(vm.fare) ?? 0,
                                forDriver: false,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(margen, 10, margen, 8),
                      child: ConfirmTripSubmitBar(onCreated: onCreated),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
