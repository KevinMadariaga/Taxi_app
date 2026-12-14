import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/modelos/location_model.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/caracteristicas/confirmar_solicitud/presentacion/vistas/confirmar_solicitud_view.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';

import '../../dominio/entidades/ubicacion_entity.dart';
import '../viewmodels/seleccion_destino_viewmodel.dart';
import 'seleccionar_ubicacion_mapa_view.dart';
import 'widgets/buscador_direccion_widgets.dart';
import 'widgets/favoritos_bottom_sheet.dart';
import 'widgets/pegar_ubicacion_modal.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Pantalla de selección de destino. Reemplaza a la legacy
/// `DestinoSeleccionView` (`screens/.../SeleccionDestino.dart`) — misma forma
/// de constructor para que los call-sites existentes no cambien.
class SeleccionDestinoScreen extends StatefulWidget {
  const SeleccionDestinoScreen({
    super.key,
    this.currentLocation,
    this.origenDireccionInicial,
    this.vehiculoInicial = VehicleType.carro,
  });

  final LatLng? currentLocation;
  final String? origenDireccionInicial;

  /// Se pasa tal cual a confirmar solicitud.
  final VehicleType vehiculoInicial;

  @override
  State<SeleccionDestinoScreen> createState() => _SeleccionDestinoScreenState();
}

class _SeleccionDestinoScreenState extends State<SeleccionDestinoScreen> {
  late final SeleccionDestinoViewModel _vm = SeleccionDestinoViewModel();
  final TextEditingController _destinoController = TextEditingController();
  final FocusNode _destinoFocus = FocusNode();
  Timer? _debounce;

  bool _isPreparingNavigation = false;
  String _navigationMessage = 'Preparando...';

  @override
  void initState() {
    super.initState();
    _vm.init(
      posicionInicial: widget.currentLocation,
      direccionInicial: widget.origenDireccionInicial,
    );
    _vm.cargarHistorial();
    _destinoFocus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _destinoController.dispose();
    _destinoFocus.dispose();
    _vm.dispose();
    super.dispose();
  }

  // ── Acciones ─────────────────────────────────────────────────────────────

  void _onDestinoChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      _vm.buscarSugerencias(value);
    });
  }

  Future<void> _cerrarTeclado() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  /// Guarda única de "una acción de selección a la vez" para TODA la lista
  /// (favoritos, pegar, sugerencia, historial, elegir en el mapa): antes
  /// cada handler tenía su propio criterio (algunos ninguno), así que un
  /// doble tap sobre un ítem de la lista —muy fácil cuando hay que esperar
  /// la resolución de Places antes de navegar— podía disparar el mismo
  /// tap dos veces (dos `Navigator.push` apilados). Bloquea de inmediato
  /// (antes de cualquier `await`) y muestra el overlay de carga desde el
  /// primer toque, no solo en el paso final — es la parte que se sentía
  /// "lenta" porque no había ninguna señal visual entre el tap y que algo
  /// pasara.
  Future<void> _conGuardaDeSeleccion(
    Future<void> Function() accion, {
    String mensaje = 'Abriendo ubicación...',
  }) async {
    if (_isPreparingNavigation) return;
    setState(() {
      _isPreparingNavigation = true;
      _navigationMessage = mensaje;
    });
    try {
      await accion();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'SeleccionDestinoScreen');
    } finally {
      if (mounted) {
        setState(() {
          _isPreparingNavigation = false;
          _navigationMessage = 'Preparando...';
        });
      }
    }
  }

  Future<void> _tapFavoritos() => _conGuardaDeSeleccion(() async {
    final favorito = await mostrarFavoritosBottomSheet(context, vm: _vm);
    if (favorito == null || favorito.position == null || !mounted) return;
    await _confirmarUbicacionYNavegar(favorito.position!, favorito.direccion);
  });

  /// El pegado ya pasa por `SeleccionarUbicacionMapaView` dentro del propio
  /// modal (ver `mostrarPegarUbicacionModal`) y devuelve un resultado ya
  /// confirmado — a diferencia de favoritos/sugerencias, acá no hace falta
  /// un segundo paso de mapa, se va directo al preview.
  Future<void> _tapPegarUbicacion() => _conGuardaDeSeleccion(() async {
    final resultado = await mostrarPegarUbicacionModal(context, vm: _vm);
    if (resultado == null || !mounted) return;
    final direccion = resultado.direccion?.trim().isNotEmpty == true
        ? resultado.direccion!.trim()
        : textoSinDireccion;
    _destinoController.text = direccion;
    await _irAMapPreview(resultado.position, direccion);
  });

  Future<void> _tapSugerencia(UbicacionEntity sugerencia) =>
      _conGuardaDeSeleccion(() async {
        var posicion = sugerencia.position;
        var direccion = sugerencia.direccion;

        // Único paso realmente lento del flujo: sin posición cacheada hay
        // que resolver el detalle del lugar contra Places (red + Cloud
        // Function). El overlay ya está visible desde `_conGuardaDeSeleccion`
        // antes de llegar acá, así que la espera se ve, no se siente
        // colgada.
        if (posicion == null && sugerencia.placeId != null) {
          final detalle = await _vm.resolverDetalleLugar(sugerencia.placeId!);
          if (detalle == null || detalle.position == null) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('No se pudo abrir esta ubicación.')),
            );
            return;
          }
          posicion = detalle.position;
          if (detalle.direccion.isNotEmpty) direccion = detalle.direccion;
        }
        if (posicion == null) return;

        await _confirmarUbicacionYNavegar(posicion, direccion);
      });

  Future<void> _tapHistorial(UbicacionEntity item) =>
      _conGuardaDeSeleccion(() async {
        final posicion = item.position;
        if (posicion == null) return;
        await _confirmarUbicacionYNavegar(posicion, item.direccion);
      });

  /// El usuario elige "Elegir en el mapa" en vez de buscar por texto:
  /// arranca en el origen ya conocido (o `currentLocation` si el origen
  /// todavía no resolvió) y reusa el mismo picker con pin central que ya
  /// usan favoritos/sugerencias/pegar — hereda gratis el registro en
  /// historial y la navegación al preview.
  Future<void> _tapElegirEnMapa() => _conGuardaDeSeleccion(() async {
    final origen = _vm.origenPosition ?? widget.currentLocation;
    if (origen == null) return;
    // Se abre sobre el origen con su dirección ya resuelta; si todavía no la
    // hay, va vacía y el mapa la geocodifica. Antes se pasaban las
    // coordenadas como texto y el usuario veía "8.23, -73.34" de entrada.
    await _confirmarUbicacionYNavegar(
      origen,
      _vm.origenDireccion,
      titulo: 'Elige tu destino en el mapa',
    );
  });

  /// Toda selección de destino (sugerencia de búsqueda, favorito o "elegir
  /// en el mapa") pasa por acá: abre el mapa movible ya centrado en esa
  /// ubicación para que el usuario la ajuste/confirme, y al confirmar sigue
  /// directo al preview — esta pantalla ya no tiene un botón de "confirmar
  /// destino" propio. Ya corre dentro de la guarda de `_conGuardaDeSeleccion`
  /// (todos sus llamadores pasan por ahí), así que no repite su propio guard.
  Future<void> _confirmarUbicacionYNavegar(
    LatLng posicionInicial,
    String direccionInicial, {
    String titulo = 'Confirma tu destino',
  }) async {
    await _cerrarTeclado();
    if (!mounted) return;
    final resultado = await Navigator.of(context)
        .push<SeleccionUbicacionResult>(
          MaterialPageRoute(
            builder: (_) => SeleccionarUbicacionMapaView(
              ubicacionInicial: posicionInicial,
              direccionInicial: direccionInicial,
              titulo: titulo,
            ),
          ),
        );
    if (resultado == null || !mounted) return;
    final direccionFinal = resultado.direccion?.trim().isNotEmpty == true
        ? resultado.direccion!.trim()
        : direccionInicial;
    _destinoController.text = direccionFinal;
    unawaited(
      _vm.registrarDestinoReciente(
        nombre: direccionFinal,
        direccion: direccionFinal,
        posicion: resultado.position,
      ),
    );
    await _irAMapPreview(resultado.position, direccionFinal);
  }

  /// Sin guard propio: todos sus llamadores (`_tapPegarUbicacion`,
  /// `_confirmarUbicacionYNavegar`) ya corren dentro de
  /// `_conGuardaDeSeleccion`.
  Future<void> _irAMapPreview(LatLng destino, String destinoDireccion) async {
    final origen = _vm.origenPosition;
    if (origen == null) return;

    if (mounted) setState(() => _navigationMessage = 'Preparando ruta...');
    await _cerrarTeclado();
    if (!mounted) return;

    final origenModel = LocationModel(
      position: origen,
      title: _vm.origenDireccion,
      subtitle: _vm.origenDireccion,
    );
    final destinoModel = LocationModel(
      position: destino,
      title: destinoDireccion,
      subtitle: destinoDireccion,
    );

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConfirmarSolicitudView(
          origen: origenModel,
          destino: destinoModel,
          vehiculoInicial: widget.vehiculoInicial,
        ),
      ),
    );
  }

  Future<bool> _manejarBack() async {
    await _cerrarTeclado();
    if (!mounted) return false;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
      return false;
    }
    navigator.pushReplacementNamed(RutasApp.clienteInicio);
    return false;
  }

  // ── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bool isTablet = size.width >= 600;
    final double hPad = isTablet ? 32.w : 16.w;

    return ChangeNotifierProvider.value(
      value: _vm,
      child: Consumer<SeleccionDestinoViewModel>(
        builder: (context, vm, _) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (_, _) => _manejarBack(),
            child: Scaffold(
              backgroundColor: context.palette.background,
              appBar: appBarNeutra(
                context,
                titulo: '¿A dónde vamos?',
                leading: IconButton(
                  tooltip: 'Atrás',
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
                  onPressed: () async {
                    if (await _manejarBack()) return;
                  },
                ),
              ),
              body: SafeArea(
                child: Stack(
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: 8.h),
                          const _ComoFunciona(),
                          SizedBox(height: 12.h),
                          CampoBuscarDireccion(
                            controller: _destinoController,
                            focusNode: _destinoFocus,
                            onChanged: _onDestinoChanged,
                            onClear: () {
                              _destinoController.clear();
                              _vm.limpiarDestino();
                            },
                            onElegirEnMapa: _tapElegirEnMapa,
                          ),
                          SizedBox(height: 12.h),
                          Expanded(
                            child: vm.sugerencias.isNotEmpty
                                ? ListaSugerencias(
                                    sugerencias: vm.sugerencias,
                                    onTap: _tapSugerencia,
                                  )
                                : SingleChildScrollView(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // Favoritos/pegar ubicación primero,
                                        // debajo de "Tu Destino"; el
                                        // historial va después de esos
                                        // botones, no antes.
                                        SeccionAcciones(
                                          onFavoritos: _tapFavoritos,
                                          onPegarUbicacion: _tapPegarUbicacion,
                                        ),
                                        if (vm.historial.isNotEmpty) ...[
                                          SizedBox(height: 8.h),
                                          SeccionHistorial(
                                            historial: vm.historial,
                                            onTap: _tapHistorial,
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                          ),
                          SizedBox(height: 12.h),
                        ],
                      ),
                    ),
                    if (_isPreparingNavigation)
                      OverlayCargando(message: _navigationMessage),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Secciones visuales
// ─────────────────────────────────────────────────────────────────────────────

/// Línea corta que explica las tres formas de elegir el destino.
class _ComoFunciona extends StatelessWidget {
  const _ComoFunciona();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 1.h),
          child: Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppColores.primary,
          ),
        ),
        SizedBox(width: 8.w),
        Expanded(
          child: Text(
            'Escribe la dirección y elígela de la lista, márcala en el mapa '
            'o toca un favorito o un destino reciente.',
            style: TextStyle(
              fontSize: 12.5.sp,
              height: 1.35,
              color: palette.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}
