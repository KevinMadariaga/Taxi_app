import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';
import 'package:taxi_app/ui/driver_trip/view_models/driver_trip_view_model.dart';

import 'client_header.dart';

/// Arriba, a quién recoger o llevar y cuánto falta.
class DriverTripStatus extends StatelessWidget {
  const DriverTripStatus({super.key, required this.vm});

  final DriverTripViewModel vm;

  String get _title {
    final name = (vm.trip?.client.name ?? '').trim();
    final first = name.split(RegExp(r'\s+')).first;
    if (vm.onBoard) {
      return first.isEmpty
          ? 'Lleva al cliente a su destino'
          : 'Lleva a $first a su destino';
    }
    return first.isEmpty ? 'Recoge al cliente' : 'Recoge a $first';
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: vm,
    builder: (context, _) => TripStatusCard(
      title: _title,
      eta: vm.leg.eta == null ? null : vm.etaText,
      distance: vm.leg.distanceMeters == null ? null : vm.distanceText,
      progress: vm.leg.progress,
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
    required this.onArrival,
    required this.onEnterCode,
    required this.onFinish,
  });

  final DriverTripViewModel vm;
  final VoidCallback onChat;
  final VoidCallback onDetails;
  final VoidCallback onArrival;
  final VoidCallback onEnterCode;
  final VoidCallback onFinish;

  ({String label, IconData icon, VoidCallback? onTap}) get _action {
    final status = vm.status;
    if (status == SolicitudEstado.enEspera) {
      return (
        label: 'Esperando confirmación...',
        icon: Icons.hourglass_top_rounded,
        onTap: null,
      );
    }
    if (status == SolicitudEstado.enCamino) {
      return (
        label: 'Comenzar ruta',
        icon: Icons.route_rounded,
        onTap: onEnterCode,
      );
    }
    if (status == SolicitudEstado.enRuta) {
      return (
        label: vm.canFinish
            ? 'Terminar viaje'
            : 'Acércate para terminar el viaje',
        icon: Icons.flag_rounded,
        onTap: vm.canFinish ? onFinish : null,
      );
    }
    // Mientras la pantalla sale: no se puede reportar la llegada a un viaje
    // ya cerrado.
    if (status != null && SolicitudEstado.isTerminal(status)) {
      return (
        label: 'Viaje finalizado',
        icon: Icons.check_circle_outline_rounded,
        onTap: null,
      );
    }
    if (vm.arrivalReported) {
      return (label: 'Enviado', icon: Icons.check, onTap: null);
    }
    return (
      label: vm.canReportArrival
          ? 'Ya llegué al punto'
          : 'Acércate para reportar llegada',
      icon: Icons.my_location_rounded,
      onTap: vm.canReportArrival ? onArrival : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final action = _action;
        final fare = vm.trip?.fare ?? 0;
        final navigate = AppButton(
          secondary: true,
          height: 44,
          label: 'Navegar',
          leading: Icons.navigation_rounded,
          onPressed: vm.openNavigation,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: ClientHeader(
                    name: vm.clientName,
                    photoUrl: vm.trip?.client.photoUrl ?? '',
                    address: vm.targetAddress,
                    isDestination: vm.onBoard,
                    clientId: vm.trip?.client.id,
                  ),
                ),
                const SizedBox(width: 10),
                // "Cancelar viaje" vive ahí dentro.
                // Con letra grande no le quita el ancho al nombre.
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 112),
                  child: AppButton(
                    label: 'Detalles',
                    secondary: true,
                    height: 44,
                    expand: false,
                    onPressed: onDetails,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (vm.onBoard && fare > 0) ...[
              _Charge(
                fare: fare,
                method: vm.trip?.paymentMethod ?? '',
                adjustment: vm.trip?.fareAdjustment ?? 0,
              ),
              const SizedBox(height: 12),
            ],
            // Con el pasajero a bordo no hay a quién escribirle.
            if (vm.onBoard)
              navigate
            else
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      secondary: true,
                      height: 44,
                      label: 'Chat',
                      leading: Icons.chat_bubble_outline,
                      onPressed: onChat,
                      badgeCount: vm.chat.unreadCount,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: navigate),
                ],
              ),
            const SizedBox(height: 12),
            AppButton(
              label: action.label,
              leading: action.icon,
              loading: vm.busy,
              onPressed: action.onTap,
            ),
          ],
        );
      },
    );
  }
}

/// Cuánto y cómo cobrar, a la vista durante el recorrido al destino.
class _Charge extends StatelessWidget {
  const _Charge({
    required this.fare,
    required this.method,
    required this.adjustment,
  });

  final double fare;
  final String method;
  final double adjustment;

  String get _text {
    final method = this.method.trim();
    if (method.isEmpty) return 'Valor a cobrar';
    return method.toLowerCase() == 'efectivo'
        ? 'Cobras en efectivo'
        : 'Cobras por $method';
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _text,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
                if (penaltyNote(adjustment) case final note?)
                  Text(
                    note,
                    style: TextStyle(
                      fontSize: 13,
                      color: palette.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '\$${formatCurrency(fare)}',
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
