import 'package:taxi_app/data/repositories/membership/membership_repository.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';

/// [MembershipRepository] en memoria: los pagos de cada conductor por su id.
class FakeMembershipRepository implements MembershipRepository {
  Map<String, List<MembershipPayment>> payments = {};

  @override
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) =>
      Stream.value(payments[driverId] ?? const []);
}
