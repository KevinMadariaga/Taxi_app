import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/result.dart';

/// Membresías de los conductores y sus pagos, para el administrador.
///
/// Los errores traen un mensaje para mostrar; sin red fallan y no quedan
/// pendientes.
abstract class MembershipRepository {
  /// Activa o renueva por [days] días y guarda el pago. Si todavía le quedaban
  /// días, los nuevos se suman.
  Future<Result<void>> activate(
    ManagedUser driver, {
    required int days,
    required int amount,
    required String adminId,
  });

  /// Deja de recibir viajes enseguida.
  Future<Result<void>> revoke(String driverId);

  /// Del más reciente al más viejo, en vivo.
  Stream<List<MembershipPayment>> watchPaymentsSince(DateTime since);
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId);

  /// Les avisa en el teléfono cuándo vence. Devuelve a cuántos les llegó.
  Future<Result<int>> remind(List<String> driverIds);
}
