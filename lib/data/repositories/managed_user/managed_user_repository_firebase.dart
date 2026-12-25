import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/managed_user/managed_user_firestore_service.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'managed_user_repository.dart';

class ManagedUserRepositoryFirebase implements ManagedUserRepository {
  ManagedUserRepositoryFirebase({required ManagedUserFirestoreService service})
    : _service = service;

  final ManagedUserFirestoreService _service;

  Future<Result<T>> _run<T>(String reason, Future<T> Function() action) async {
    try {
      return Result.ok(await action().timeout(const Duration(seconds: 40)));
    } on AppException catch (e) {
      return Result.error(e);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'managed_user: $reason');
      return const Result.error(
        AppException('No se pudo guardar. Revisa tu conexión.'),
      );
    }
  }

  @override
  Stream<List<ManagedUser>> watchDrivers() => _service.watchDrivers();

  @override
  Future<Result<List<ManagedUser>>> loadClients() async {
    try {
      return Result.ok(await _service.loadClients());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'managed_user: clientes');
      return const Result.error(
        AppException('No se pudieron cargar. Revisa tu conexión.'),
      );
    }
  }

  @override
  Stream<ManagedUser?> watch(String userId) => _service.watch(userId);

  @override
  Future<Result<void>> removeDriver(String userId) =>
      _run('quitar conductor', () => _service.removeDriver(userId));

  @override
  Future<Result<void>> setDisabled(
    String userId,
    bool disabled, {
    required String adminId,
  }) => _run(
    disabled ? 'deshabilitar' : 'habilitar',
    () => disabled
        ? _service.disable(userId, adminId: adminId)
        : _service.enable(userId),
  );

  @override
  Future<Result<AdminProfile>> adminProfile(String adminId) =>
      _run('perfil', () => _service.adminProfile(adminId));

  @override
  Future<Result<void>> setRequestAlerts(String adminId, {required bool all}) =>
      _run('avisos', () => _service.setRequestAlerts(adminId, all: all));
}
