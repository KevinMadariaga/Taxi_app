import 'driver_profile.dart';
import 'payment_accounts.dart';
import 'vehicle.dart';

/// Datos de la pantalla Cuenta, de cliente y de conductor.
class AccountProfile {
  const AccountProfile({
    required this.driver,
    this.firstName = '',
    this.lastName = '',
    this.phone = '',
    this.email = '',
    this.photoUrl = '',
    this.vehicles = const [],
    this.isReceiptInReview = false,
    this.payments = const PaymentAccounts(),
  });

  final String firstName;
  final String lastName;
  final String phone;
  final String email;
  final String photoUrl;

  /// Vehículo en uso, membresía y calificación como conductor.
  final DriverProfile driver;
  final List<Vehicle> vehicles;

  /// Dónde le pagan al conductor por Nequi o transferencia.
  final PaymentAccounts payments;

  /// Mandó el comprobante de pago y ningún administrador lo ha aprobado.
  final bool isReceiptInReview;

  String get displayName {
    final name = '$firstName $lastName'.trim();
    return name.isEmpty ? 'Usuario' : name;
  }

  /// Ya tiene vehículo: pasa a conductor sin volver a registrarse.
  bool get isRegisteredDriver =>
      (driver.plate ?? '').isNotEmpty &&
      (driver.vehiclePhotoUrl ?? '').isNotEmpty;

  AccountProfile copyWith({
    String? firstName,
    String? email,
    String? photoUrl,
    DriverProfile? driver,
  }) => AccountProfile(
    driver: driver ?? this.driver,
    firstName: firstName ?? this.firstName,
    lastName: lastName,
    phone: phone,
    email: email ?? this.email,
    photoUrl: photoUrl ?? this.photoUrl,
    vehicles: vehicles,
    isReceiptInReview: isReceiptInReview,
    payments: payments,
  );
}
