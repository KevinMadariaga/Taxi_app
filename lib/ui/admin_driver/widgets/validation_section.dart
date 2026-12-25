import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/ui/admin_driver/view_models/admin_driver_view_model.dart';
import 'package:taxi_app/ui/core/membership_text.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';
import 'package:taxi_app/widgets/visor_foto_pantalla_completa.dart';

/// Los tres pasos del conductor, con la fecha en que se aprobaron, y cada
/// vehículo con el estado de su propia tarjeta.
class ValidationSection extends StatelessWidget {
  const ValidationSection(this.vm, this.driver, {super.key});

  final AdminDriverViewModel vm;
  final ManagedUser driver;

  Widget _step(
    BuildContext context,
    ValidationStep step,
    IconData icon,
    String title, {
    required String approved,
  }) {
    final (:done, :at) = vm.stepOf(step);
    return FilaOpcion(
      icono: icon,
      titulo: title,
      subtitulo: !done
          ? 'Falta'
          : at == null
          ? approved
          : '$approved el ${dateText(at)}',
      trailing: done
          ? Icon(
              Icons.check_rounded,
              color: context.palette.successText,
              semanticLabel: approved,
            )
          : Icon(
              Icons.remove_rounded,
              color: context.palette.textSecondary,
              semanticLabel: 'Falta',
            ),
    );
  }

  @override
  Widget build(BuildContext context) => SeccionAgrupada(
    titulo: 'Validación',
    children: [
      _step(
        context,
        ValidationStep.identity,
        Icons.badge_outlined,
        'Fotos de la cara',
        approved: 'Aprobadas',
      ),
      _step(
        context,
        ValidationStep.registration,
        Icons.assignment_ind_outlined,
        'Registro y vehículo',
        approved: 'Aprobado',
      ),
      _step(
        context,
        ValidationStep.card,
        Icons.credit_card_outlined,
        'Tarjeta de propiedad',
        approved: 'Aprobada',
      ),
      for (final vehicle in driver.profile.vehicles)
        _Vehicle(
          vehicle,
          card: vm.status.cards[vehicle.type],
          inUse:
              driver.profile.vehicles.length > 1 &&
              vehicle.type == driver.profile.driver.vehicleType,
        ),
    ],
  );
}

class _Vehicle extends StatelessWidget {
  const _Vehicle(this.vehicle, {required this.card, required this.inUse});

  final Vehicle vehicle;
  final VehicleCard? card;

  /// Con dos, cuál conduce ahora.
  final bool inUse;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final photo = vehicle.photoUrl;
    final isMoto = vehicle.type == 'moto';
    final icon = Icon(
      isMoto ? Icons.two_wheeler_rounded : Icons.directions_car_outlined,
      color: palette.textSecondary,
    );
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        spacing: 14,
        children: [
          Semantics(
            button: photo.isNotEmpty,
            label: 'Foto del vehículo',
            child: InkWell(
              onTap: photo.isEmpty
                  ? null
                  : () => mostrarFotoPantallaCompleta(context, photo),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  width: 96,
                  height: 66,
                  color: palette.grey100,
                  child: photo.isEmpty
                      ? icon
                      : Image.network(
                          photo,
                          fit: BoxFit.cover,
                          cacheWidth: 300,
                          errorBuilder: (_, _, _) => icon,
                        ),
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vehicle.plate.toUpperCase(),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                Text(
                  [
                    isMoto ? 'Moto' : 'Carro',
                    vehicle.model,
                    vehicle.color,
                  ].where((part) => part.isNotEmpty).join(' · '),
                  style: TextStyle(
                    fontSize: 13.5,
                    color: palette.textSecondary,
                  ),
                ),
                Text(
                  [
                    switch (card?.state) {
                      CardState.approved => 'Tarjeta aprobada',
                      CardState.inReview => 'Tarjeta en revisión',
                      CardState.rejected => 'Tarjeta por corregir',
                      CardState.none || null => 'Falta su tarjeta',
                    },
                    if (inUse) 'en uso',
                  ].join(' · '),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
