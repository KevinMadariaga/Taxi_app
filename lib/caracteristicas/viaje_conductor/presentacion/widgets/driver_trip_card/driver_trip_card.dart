import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/viaje_conductor/presentacion/viewmodels/viaje_conductor_viewmodel.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/ride_button_styles.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'widgets/acciones_conductor_buttons.dart';
import 'widgets/cliente_header_row.dart';

/// Arriba, a quién recoger o llevar y cuánto falta.
class DriverTripStatus extends StatelessWidget {
  const DriverTripStatus({super.key, required this.vm});

  final ViajeConductorViewModel vm;

  String get _titulo {
    final nombre = (vm.viaje?.cliente.nombre ?? '').trim();
    final primero = nombre.split(RegExp(r'\s+')).first;
    return switch (vm.tramoActual) {
      TramoViajeConductor.recogida =>
        primero.isEmpty ? 'Recoge al cliente' : 'Recoge a $primero',
      TramoViajeConductor.destino =>
        primero.isEmpty
            ? 'Lleva al cliente a su destino'
            : 'Lleva a $primero a su destino',
    };
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: vm,
    builder: (context, _) => TripStatusCard(
      title: _titulo,
      eta: vm.eta == null ? null : vm.etaText,
      distance: vm.distanceMeters == null ? null : vm.distanceText,
      progress: vm.progresoTramo,
    ),
  );
}

/// Contenido de la hoja del conductor: cliente, valor a cobrar y acciones.
class DriverTripCard extends StatelessWidget {
  const DriverTripCard({
    super.key,
    required this.vm,
    required this.onChat,
    required this.onDetails,
    required this.onReportarLlegada,
    required this.onComenzarRuta,
    required this.onTerminarViaje,
  });

  final ViajeConductorViewModel vm;
  final VoidCallback onChat;
  final VoidCallback onDetails;
  final VoidCallback onReportarLlegada;
  final VoidCallback onComenzarRuta;
  final VoidCallback onTerminarViaje;

  ({String label, IconData icon, VoidCallback? onTap}) _accionPrimaria(
    ViajeConductorViewModel vm,
  ) {
    final estado = vm.viaje?.estado;
    if (estado == SolicitudEstado.enEspera) {
      return (
        label: 'Esperando confirmación...',
        icon: Icons.hourglass_top_rounded,
        onTap: null,
      );
    }
    if (estado == SolicitudEstado.enCamino) {
      return (
        label: 'Comenzar ruta',
        icon: Icons.route_rounded,
        onTap: onComenzarRuta,
      );
    }
    if (estado == SolicitudEstado.enRuta) {
      // Gate de cercanía (60 m o ETA ≤ 5 min, ver `puedeTerminarViaje`): sin
      // esto el conductor podía tocar "Terminar viaje" apenas arrancaba la
      // ruta, mucho antes de llegar de verdad, cerrando la solicitud recién
      // empezada.
      final dentroDeRango = vm.puedeTerminarViaje;
      return (
        label: dentroDeRango
            ? 'Terminar viaje'
            : 'Acércate para terminar el viaje',
        icon: Icons.flag_rounded,
        onTap: dentroDeRango ? onTerminarViaje : null,
      );
    }
    // Estados terminales: el viaje ya cerró y la pantalla está saliendo (la
    // navegación va en un post-frame). Sin este caso caían al fallthrough de
    // "Ya llegué al punto" HABILITADO, con una ventana de un frame para
    // escribir `en espera` sobre un viaje ya completado o cancelado.
    if (estado != null && SolicitudEstado.isTerminal(estado)) {
      return (
        label: 'Viaje finalizado',
        icon: Icons.check_circle_outline_rounded,
        onTap: null,
      );
    }
    // asignado (o cualquier otro): reportar llegada, solo dentro del radio.
    final dentroDeRango = vm.puedeReportarLlegada;
    return (
      label: vm.hasReportedArrival
          ? 'Enviado'
          : (dentroDeRango
                ? 'Ya llegué al punto'
                : 'Acércate para reportar llegada'),
      icon: vm.hasReportedArrival ? Icons.check : Icons.my_location_rounded,
      onTap: (vm.hasReportedArrival || !dentroDeRango)
          ? null
          : onReportarLlegada,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final accion = _accionPrimaria(vm);
        final aBordo = vm.tramoActual == TramoViajeConductor.destino;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ClienteHeaderRow(
                    nombre: vm.clienteNombre,
                    photoUrl: vm.clientePhotoUrl,
                    // Adonde va ahora: a recogerlo o, ya a bordo, a su destino.
                    direccion: aBordo
                        ? vm.destinoDireccion
                        : vm.clienteDireccion,
                    esDestino: aBordo,
                    clienteId: vm.clienteId,
                  ),
                ),
                const SizedBox(width: 10),
                // "Cancelar viaje" vive ahí dentro.
                RidePillButton(text: 'Detalles', onPressed: onDetails),
              ],
            ),
            const SizedBox(height: 16),
            if (aBordo && vm.valorServicio > 0) ...[
              _Cobro(valor: vm.valorServicio, metodoPago: vm.metodoPago),
              const SizedBox(height: 12),
            ],
            AccionesConductorButtons(
              onChat: onChat,
              onNavegar: vm.abrirNavegacionExterna,
              onAccionPrimaria: accion.onTap,
              primaryLabel: accion.label,
              primaryIcon: accion.icon,
              chatBadgeCount: vm.chat.unreadCount,
              // Con el pasajero a bordo ya van juntos en el vehículo.
              mostrarChat: !aBordo,
              primaryLoading:
                  vm.isSendingArrival ||
                  vm.isValidatingCodigo ||
                  vm.isFinalizandoViaje ||
                  vm.isCancelandoViaje,
            ),
          ],
        );
      },
    );
  }
}

/// Cuánto y cómo cobrar, a la vista durante el recorrido al destino.
class _Cobro extends StatelessWidget {
  const _Cobro({required this.valor, required this.metodoPago});

  final double valor;
  final String metodoPago;

  String get _texto {
    final metodo = metodoPago.trim();
    if (metodo.isEmpty) return 'Valor a cobrar';
    return metodo.toLowerCase() == 'efectivo'
        ? 'Cobras en efectivo'
        : 'Cobras por $metodo';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.payments_outlined, size: 20, color: palette.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _texto,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '\$${formatCurrency(valor)}',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: palette.successText,
            ),
          ),
        ],
      ),
    );
  }
}
