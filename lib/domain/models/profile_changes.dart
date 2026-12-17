import 'dart:io';

import 'payment_accounts.dart';

/// Lo que se guarda al editar el perfil. La foto va `null` si no cambió.
class ProfileChanges {
  const ProfileChanges({
    required this.firstName,
    required this.lastName,
    required this.phone,
    this.photo,
    this.payments,
  });

  final String firstName;
  final String lastName;
  final String phone;
  final File? photo;

  /// Solo del conductor; `null` no los toca.
  final PaymentAccounts? payments;
}

class VehicleChanges {
  const VehicleChanges({
    required this.type,
    required this.plate,
    required this.model,
    required this.color,
    this.photo,
    this.photoUrl = '',
  });

  /// `carro` o `moto`.
  final String type;
  final String plate;
  final String model;
  final String color;
  final File? photo;

  /// La que ya tiene guardada.
  final String photoUrl;
}
