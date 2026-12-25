import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/result.dart';

/// Los usuarios de la app, para el administrador.
///
/// Los errores de las acciones traen un mensaje para mostrar; sin red fallan y
/// no quedan pendientes.
abstract class ManagedUserRepository {
  /// Conductores y quien pidió serlo, en vivo.
  Stream<List<ManagedUser>> watchDrivers();

  /// Clientes, una sola lectura.
  Future<Result<List<ManagedUser>>> loadClients();

  /// `null` si ya no existe.
  Stream<ManagedUser?> watch(String userId);

  /// Vuelve a ser cliente, sin membresía.
  Future<Result<void>> removeDriver(String userId);

  /// No puede entrar hasta que se habilite de nuevo.
  Future<Result<void>> setDisabled(
    String userId,
    bool disabled, {
    required String adminId,
  });

  Future<Result<AdminProfile>> adminProfile(String adminId);

  /// Avisar al administrador todas las solicitudes nuevas o, si no [all], solo
  /// las que nadie acepta.
  Future<Result<void>> setRequestAlerts(String adminId, {required bool all});
}
