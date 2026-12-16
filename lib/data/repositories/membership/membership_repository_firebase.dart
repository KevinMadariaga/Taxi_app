import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'membership_repository.dart';

class MembershipRepositoryFirebase implements MembershipRepository {
  MembershipRepositoryFirebase({required MembershipFirestoreService service})
    : _service = service;

  final MembershipFirestoreService _service;

  Future<Result<T>> _run<T>(String reason, Future<T> Function() action) async {
    try {
      return Result.ok(await action().timeout(const Duration(seconds: 40)));
    } on AppException catch (e) {
      return Result.error(e);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'membership: $reason');
      return const Result.error(
        AppException('No se pudo guardar. Revisa tu conexión.'),
      );
    }
  }

  @override
  Future<Result<void>> activate(
    ManagedUser driver, {
    required int days,
    required int amount,
    required String adminId,
  }) => _run(
    'activar',
    () => _service.activate(
      driverId: driver.id,
      driverName: driver.name,
      days: days,
      amount: amount,
      adminId: adminId,
      wasRequested: driver.activationRequested,
    ),
  );

  @override
  Future<Result<void>> revoke(String driverId) =>
      _run('revocar', () => _service.revoke(driverId));

  @override
  Stream<List<MembershipPayment>> watchPaymentsSince(DateTime since) =>
      _service.watchPaymentsSince(since);

  @override
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) => _service
      .watchPaymentsOf(driverId)
      .map(
        (payments) =>
            [...payments]..sort((a, b) => newestFirst(a.paidAt, b.paidAt)),
      );

  // ponytail: el servidor acepta 200 por llamada y 10 llamadas por hora.
  @override
  Future<Result<int>> remind(List<String> driverIds) =>
      _run('recordar', () => _service.remind(driverIds.take(200).toList()));
}
