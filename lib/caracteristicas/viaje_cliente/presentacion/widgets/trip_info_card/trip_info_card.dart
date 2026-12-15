import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/viaje_cliente/presentacion/viewmodels/viaje_cliente_viewmodel.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/ride_button_styles.dart';

import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'widgets/codigo_verificacion_banner.dart';
import 'widgets/conductor_vehiculo_info.dart';

/// Arriba, cuánto falta; con el conductor en el punto, qué hacer.
class TripInfoStatus extends StatelessWidget {
  const TripInfoStatus({super.key, required this.vm, this.codigoVerificacion});

  final ViajeClienteViewModel vm;
  final CodigoVerificacionEntity? codigoVerificacion;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final estado = vm.viaje?.estado;
        final llego =
            estado == SolicitudEstado.enEspera ||
            estado == SolicitudEstado.enCamino;
        if (llego) {
          // Solo el primer nombre, o "Tu conductor" si el viaje no lo trae.
          final nombre = (vm.viaje?.conductor.nombre ?? '').trim();
          return TripStatusCard(
            title: nombre.isEmpty
                ? 'Tu conductor ya llegó'
                : '${nombre.split(RegExp(r'\s+')).first} ya llegó por ti',
            message: CodigoVerificacionBanner.esVisible(codigoVerificacion)
                ? 'Dile el código para comenzar el viaje'
                : 'Te espera en el punto de recogida',
          );
        }
        return TripStatusCard(
          title: estado == SolicitudEstado.enRuta
              ? 'Vas hacia tu destino'
              : 'Tu conductor llega en',
          eta: vm.eta == null ? null : vm.etaText,
          distance: vm.distanceMeters == null ? null : vm.distanceText,
          progress: vm.pickupProgress,
        );
      },
    );
  }
}

/// Contenido de la hoja del cliente: código, conductor y acciones.
class TripInfoCard extends StatelessWidget {
  const TripInfoCard({
    super.key,
    required this.vm,
    required this.onChat,
    required this.onHelp,
    this.codigoVerificacion,
  });

  final ViajeClienteViewModel vm;
  final VoidCallback onChat;
  final VoidCallback onHelp;

  /// Código PIN ya resuelto por `ViajeClienteScreen`, dueña del stream.
  final CodigoVerificacionEntity? codigoVerificacion;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final enRuta = vm.viaje?.estado == SolicitudEstado.enRuta;
        final ayuda = RideSecondaryButton(
          text: 'Ayuda',
          icon: Icons.help_outline,
          onPressed: onHelp,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (CodigoVerificacionBanner.esVisible(codigoVerificacion)) ...[
              CodigoVerificacionBanner(codigo: codigoVerificacion),
              const SizedBox(height: 16),
              Divider(height: 1, color: palette.divider),
              const SizedBox(height: 16),
            ],
            if (enRuta && vm.direccionActual.isNotEmpty) ...[
              Row(
                children: [
                  Icon(
                    Icons.flag_outlined,
                    size: 20,
                    color: palette.textSecondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      vm.direccionActual,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            ConductorVehiculoInfo(
              nombre: vm.conductorNombre,
              fotoConductorUrl: vm.conductorFotoUrl,
              placa: vm.placaVehiculo,
              descripcionVehiculo: vm.descripcionVehiculo,
              calificacion: vm.calificacionConductor,
            ),
            const SizedBox(height: 16),
            // El chat solo mientras el pasajero espera al conductor: en ruta
            // ya van juntos en el vehículo.
            if (enRuta)
              ayuda
            else
              Row(
                children: [
                  Expanded(
                    child: RideSecondaryButton(
                      text: 'Chat',
                      icon: Icons.chat_bubble_outline,
                      onPressed: onChat,
                      badgeCount: vm.chat.unreadCount,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: ayuda),
                ],
              ),
          ],
        );
      },
    );
  }
}
