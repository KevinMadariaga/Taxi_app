import 'package:flutter/material.dart';
import 'package:taxi_app/ui/confirm_trip/view_models/confirm_trip_view_model.dart';
import 'package:taxi_app/ui/core/widgets/vehicle_fare_sheet.dart';

/// "Elige tu vehículo" antes de pedir. `true` si confirmó (vehículo y valor
/// ya aplicados al [vm]); `false`/`null` si cerró: quien llama no sigue.
Future<bool?> showVehicleTypeSheet(
  BuildContext context,
  ConfirmTripViewModel vm,
) async {
  final choice = await showVehicleFareSheet(
    context,
    initial: vm.vehicle,
    fareFor: vm.fareFor,
    validate: (digits, type) => vm.validateFare(digits, type: type),
  );
  if (choice == null) return false;
  vm
    ..setVehicle(choice.vehicle)
    ..setFare(choice.digits);
  return true;
}
