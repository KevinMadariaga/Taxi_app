import 'package:taxi_app/domain/models/membership_payment.dart';

/// Pagos de membresía ya registrados, para el administrador (spec 001 RF-45).
/// Solo lectura: la membresía ya no se activa ni se renueva.
abstract class MembershipRepository {
  /// Del más reciente al más viejo, en vivo.
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId);
}
