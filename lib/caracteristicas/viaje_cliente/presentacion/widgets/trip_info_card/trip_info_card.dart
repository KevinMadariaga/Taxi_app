import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/viewmodels/viaje_cliente_viewmodel.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/widgets/barra_progreso_direccional.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/utils/trip_card_metrics.dart';
import 'package:taxi_app/caracteristicas/viaje_compartido/presentacion/widgets/eta_distancia_row.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/ride_button_styles.dart';

import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

import 'widgets/codigo_verificacion_banner.dart';
import 'widgets/conductor_vehiculo_info.dart';

/// LA tarjeta del cliente: reemplaza `UserTripInfoCard`. Orquestador
/// delgado, mismo criterio que `DriverTripCard` — escucha el viewmodel
/// directamente vía `AnimatedBuilder`.
///
/// Siempre muestra el contenido completo — sin colapsar/expandir, ocupa la
/// mitad superior fija de la pantalla (ver `ViajeClienteScreen`).
class TripInfoCard extends StatefulWidget {
  const TripInfoCard({
    super.key,
    required this.vm,
    required this.onChat,
    required this.onDetails,
    required this.onHelp,
    required this.onCancel,
    this.codigoVerificacion,
    this.onEmergency,
  });

  final ViajeClienteViewModel vm;
  final VoidCallback onChat;
  final VoidCallback onDetails;
  final VoidCallback onHelp;
  final VoidCallback onCancel;

  /// Código PIN ya resuelto por `ViajeClienteScreen` (dueña del stream, porque
  /// también decide con él cuánto alto darle a esta tarjeta).
  final CodigoVerificacionEntity? codigoVerificacion;

  final VoidCallback? onEmergency;

  @override
  State<TripInfoCard> createState() => _TripInfoCardState();
}

class _TripInfoCardState extends State<TripInfoCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progressController;
  late final Animation<double> _progressAnimation;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      value: widget.vm.pickupProgress.clamp(0.0, 1.0),
    );
    _progressAnimation = CurvedAnimation(
      parent: _progressController,
      curve: Curves.easeOut,
    );
    widget.vm.addListener(_syncProgress);
  }

  void _syncProgress() {
    final target = widget.vm.pickupProgress.clamp(0.0, 1.0);
    if ((target - _progressController.value).abs() > 0.001) {
      _progressController.animateTo(
        target,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    widget.vm.removeListener(_syncProgress);
    _progressController.dispose();
    super.dispose();
  }

  String _titulo(ViajeClienteViewModel vm) {
    final estado = vm.viaje?.estado;
    // Constantes en vez del literal crudo `'en camino'`, que era la única
    // comparación de estado sin normalizar que quedaba en el repo.
    if (estado == SolicitudEstado.enRuta) return 'En viaje hacia tu destino';
    if (estado == SolicitudEstado.enCamino) return 'Vas en camino al vehículo';
    return 'Conductor llegando a tu ubicación';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.vm,
      builder: (context, _) {
        final vm = widget.vm;
        final m = TripCardMetrics.of(context);

        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: m.paddingVertical,
          ),
          decoration: BoxDecoration(
            color: context.palette.cardBackground,
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: SafeArea(
            bottom: false,
            // En tablet el contenido va centrado, no estirado.
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(height: m.gapSuperior),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: context.palette.brandChipBackground,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _titulo(vm),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                            color: context.palette.brandChipText,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: m.gapTitulo),
                    CodigoVerificacionBanner(codigo: widget.codigoVerificacion),
                    SizedBox(height: m.gapSeccion),
                    ConductorVehiculoInfo(
                      nombre: vm.conductorNombre,
                      fotoConductorUrl: vm.conductorFotoUrl,
                      fotoVehiculoUrl: vm.vehiculoFotoUrl,
                      placa: vm.placaVehiculo,
                      descripcionVehiculo: vm.descripcionVehiculo,
                      calificacion: vm.calificacionConductor,
                      isMoto: vm.isMoto,
                      avatarRadius: m.avatarRadius,
                      vehiculoWidth: m.vehiculoWidth,
                      vehiculoHeight: m.vehiculoHeight,
                    ),
                    SizedBox(height: m.gapCompacto),
                    EtaDistanciaRow(
                      etaText: vm.etaText,
                      distanceText: vm.distanceText,
                      expanded: true,
                      showLabel: false,
                    ),
                    SizedBox(height: m.gapSeccion),
                    BarraProgresoDireccional(
                      animation: _progressAnimation,
                      isMoto: vm.isMoto,
                      circleSize: m.barraCircleSize,
                      vehicleIconRatio: 24 / 44,
                    ),
                    SizedBox(height: m.gapSeccion),
                    if (widget.onEmergency != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: widget.onEmergency,
                          style: dangerOutlinedStyle(context),
                          icon: Icon(Icons.emergency_rounded, size: 18),
                          label: Text(
                            'Llamar emergencia',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: m.gapSeccion),
                    ],
                    // El chat solo mientras el pasajero espera al conductor. Una vez
                    // "En viaje hacia tu destino" ya van juntos en el vehículo y
                    // escribirse no tiene sentido: "Ayuda" toma el ancho completo.
                    if (vm.viaje?.estado == SolicitudEstado.enRuta)
                      RideSecondaryButton(
                        text: 'Ayuda',
                        icon: Icons.help_outline,
                        onPressed: widget.onHelp,
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: RideSecondaryButton(
                              text: 'Chat',
                              icon: Icons.chat_bubble_outline,
                              onPressed: widget.onChat,
                              badgeCount: vm.chat.unreadCount,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: RideSecondaryButton(
                              text: 'Ayuda',
                              icon: Icons.help_outline,
                              onPressed: widget.onHelp,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
