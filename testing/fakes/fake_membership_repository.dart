import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [MembershipRepository] en memoria.
class FakeMembershipRepository implements MembershipRepository {
  List<MembershipPayment> payments = [];
  bool fail = false;

  final activated = <({String driver, int days, int amount, String admin})>[];
  final revoked = <String>[];
  final reminded = <List<String>>[];
  DateTime? paymentsSince;

  static const _error = AppException('Revisa tu conexión.');

  @override
  Future<Result<void>> activate(
    ManagedUser driver, {
    required int days,
    required int amount,
    required String adminId,
  }) async {
    if (fail) return const Result.error(_error);
    activated.add((
      driver: driver.id,
      days: days,
      amount: amount,
      admin: adminId,
    ));
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> revoke(String driverId) async {
    if (fail) return const Result.error(_error);
    revoked.add(driverId);
    return const Result.ok(null);
  }

  @override
  Stream<List<MembershipPayment>> watchPaymentsSince(DateTime since) {
    paymentsSince = since;
    return Stream.value(payments);
  }

  @override
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) =>
      Stream.value([
        for (final p in payments)
          if (p.driverId == driverId) p,
      ]);

  @override
  Future<Result<int>> remind(List<String> driverIds) async {
    if (fail) return const Result.error(_error);
    reminded.add(driverIds);
    return Result.ok(driverIds.length);
  }
}
