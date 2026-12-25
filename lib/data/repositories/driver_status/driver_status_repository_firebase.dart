import 'package:taxi_app/data/services/driver_status/driver_status_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_status_repository.dart';

class DriverStatusRepositoryFirebase implements DriverStatusRepository {
  DriverStatusRepositoryFirebase({
    required DriverStatusFirestoreService service,
  }) : _service = service;

  final DriverStatusFirestoreService _service;

  @override
  Stream<DriverStatus> watch(String uid) => _service.watch(uid);

  @override
  Stream<CommissionProgram> watchProgram() => _service.watchProgram();

  @override
  Stream<List<String>> watchPendingReview() => _service.watchPendingReview();

  @override
  Future<Result<void>> activateProgram() =>
      guardResult(_service.activateProgram);

  @override
  Future<Result<void>> terminateMemberships() =>
      guardResult(_service.terminateMemberships);

  @override
  Stream<Map<String, DriverStatus>> watchVerified() => _service.watchVerified();

  @override
  Stream<int> watchMissingCards() => _service.watchMissingCards();

  @override
  Future<Result<void>> setCardRequirement(bool on) =>
      guardResult(() => _service.setCardRequirement(on));
}
