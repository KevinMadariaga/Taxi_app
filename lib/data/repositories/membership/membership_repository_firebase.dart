import 'package:taxi_app/data/services/membership/membership_firestore_service.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/domain/models/membership_payment.dart';

import 'membership_repository.dart';

class MembershipRepositoryFirebase implements MembershipRepository {
  MembershipRepositoryFirebase({required MembershipFirestoreService service})
    : _service = service;

  final MembershipFirestoreService _service;

  @override
  Stream<List<MembershipPayment>> watchPaymentsOf(String driverId) => _service
      .watchPaymentsOf(driverId)
      .map(
        (payments) =>
            [...payments]..sort((a, b) => newestFirst(a.paidAt, b.paidAt)),
      );
}
