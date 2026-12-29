import 'package:flutter/material.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/trip_layout.dart';

import 'driver_vehicle_info.dart';
import 'pickup_code_banner.dart';

/// Arriba, cuánto falta; con el conductor en el punto, qué hacer.
class ClientTripStatus extends StatelessWidget {
  const ClientTripStatus({super.key, required this.vm});

  final ClientTripViewModel vm;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final arrived =
            vm.status == SolicitudEstado.enEspera ||
            vm.status == SolicitudEstado.enCamino;
        if (arrived) {
          // Solo el primer nombre, o "Tu conductor" si el viaje no lo trae.
          final name = (vm.trip?.driver.name ?? '').trim();
          return TripStatusCard(
            title: name.isEmpty
                ? 'Tu conductor ya llegó'
                : '${name.split(RegExp(r'\s+')).first} ya llegó por ti',
            message: vm.pickupCode != null
                ? 'Dile el código para comenzar el viaje'
                : 'Te espera en el punto de recogida',
          );
        }
        if (vm.hasRideProgress) {
          return TripStatusCard(
            title: 'Llegas a tu destino en',
            eta: vm.etaText,
            distance: vm.distanceText,
            progress: vm.progress,
          );
        }
        if (vm.onBoard) {
          return const TripStatusCard(
            title: 'Vas hacia tu destino',
            message: 'Que tengas buen viaje',
          );
        }
        return TripStatusCard(
          title: 'Tu conductor llega en',
          eta: vm.eta == null ? null : vm.etaText,
          distance: vm.distanceMeters == null ? null : vm.distanceText,
          progress: vm.progress,
        );
      },
    );
  }
}

/// Contenido de la hoja del cliente: código, conductor y acciones.
class ClientTripCard extends StatelessWidget {
  const ClientTripCard({
    super.key,
    required this.vm,
    required this.onChat,
    required this.onHelp,
  });

  final ClientTripViewModel vm;
  final VoidCallback onChat;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return AnimatedBuilder(
      animation: vm,
      builder: (context, _) {
        final help = AppButton(
          secondary: true,
          height: 44,
          label: 'Ayuda',
          leading: Icons.help_outline,
          onPressed: onHelp,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (vm.pickupCode != null) ...[
              PickupCodeBanner(code: vm.pickupCode!),
              const SizedBox(height: 16),
              Divider(height: 1, color: palette.divider),
              const SizedBox(height: 16),
            ],
            if (vm.onBoard && vm.targetAddress.isNotEmpty) ...[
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
                      vm.targetAddress,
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
            DriverVehicleInfo(
              name: vm.driverName,
              photoUrl: vm.trip?.driver.photoUrl ?? '',
              plate: vm.trip?.driver.plate ?? '',
              vehicle: vm.vehicleDescription,
              rating: vm.trip?.driver.rating ?? 0,
              // Mientras lo espera, para reconocerlo en la calle.
              vehiclePhotoUrl: vm.trip?.driver.vehiclePhotoUrl ?? '',
              isMoto: vm.onBoard ? null : vm.trip?.isMoto,
            ),
            const SizedBox(height: 16),
            // El chat solo mientras el pasajero espera al conductor: en ruta
            // ya van juntos en el vehículo.
            if (vm.onBoard)
              help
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
                  Expanded(child: help),
                ],
              ),
          ],
        );
      },
    );
  }
}
