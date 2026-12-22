import 'dart:typed_data';

import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/utils/result.dart';

import 'identity_repository.dart';

class IdentityRepositoryFirebase implements IdentityRepository {
  IdentityRepositoryFirebase({required IdentityService service})
    : _service = service;

  final IdentityService _service;

  @override
  Future<Result<void>> consent(String version) =>
      guardResult(() => _service.consent(version));

  @override
  Future<Result<void>> submit({
    required String uid,
    required List<Uint8List> captures,
  }) => guardResult(() => _service.submit(uid: uid, captures: captures));

  @override
  Future<Result<void>> withdraw() => guardResult(_service.withdraw);

  @override
  Stream<List<IdentityReview>> watchPending() => _service.watchPending();

  @override
  Stream<List<IdentityDecision>> watchDecisions(String driverId) =>
      _service.watchDecisions(driverId);

  @override
  Future<Result<ReviewPhotoUrls>> photoUrls(IdentityReview review) =>
      guardResult(() => _service.photoUrls(review));

  @override
  Future<Result<void>> approve({
    required String driverId,
    required String submissionId,
  }) => guardResult(
    () => _service.approve(driverId: driverId, submissionId: submissionId),
  );

  @override
  Future<Result<void>> reject({
    required String driverId,
    required String submissionId,
    required bool byPhotos,
    required String reason,
  }) => guardResult(
    () => _service.reject(
      driverId: driverId,
      submissionId: submissionId,
      byPhotos: byPhotos,
      reason: reason,
    ),
  );

  @override
  Future<Result<void>> unlock(String driverId) =>
      guardResult(() => _service.unlock(driverId));
}
