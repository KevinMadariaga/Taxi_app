import 'dart:typed_data';

import 'package:taxi_app/data/services/identity/identity_service.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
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
  Stream<bool> watchClientRequirement() => _service.watchClientRequirement();

  @override
  Future<Result<void>> setClientRequirement(bool on) =>
      guardResult(() => _service.setClientRequirement(on));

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
  Future<Result<CardPhotoUrls>> cardPhotoUrls(VehicleCard card) =>
      guardResult(() => _service.cardPhotoUrls(card));

  @override
  Future<Result<IdentityApproval>> approve({
    required String driverId,
    required String submissionId,
    required AccountRole seenRole,
  }) => guardResult(
    () => _service.approve(
      driverId: driverId,
      submissionId: submissionId,
      seenRole: seenRole,
    ),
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

  @override
  Future<Result<void>> approveRegistration(
    String uid, {
    String? cardSeen,
    Vehicle? vehicleSeen,
  }) => guardResult(
    () => _service.approveRegistration(
      uid,
      cardSeen: cardSeen,
      vehicleSeen: vehicleSeen,
    ),
  );

  @override
  Future<Result<void>> rejectRegistration(
    String uid, {
    Vehicle? vehicleSeen,
    required String reason,
    required RejectedPart part,
  }) => guardResult(
    () => _service.rejectRegistration(
      uid,
      reason: reason,
      part: part,
      vehicleSeen: vehicleSeen,
    ),
  );

  @override
  Future<Result<void>> approveCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
  }) => guardResult(
    () => _service.approveCard(
      uid: uid,
      type: type,
      submissionId: submissionId,
      vehicleSeen: vehicleSeen,
    ),
  );

  @override
  Future<Result<void>> rejectCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
    required String reason,
    required RejectedPart part,
  }) => guardResult(
    () => _service.rejectCard(
      vehicleSeen: vehicleSeen,
      uid: uid,
      type: type,
      submissionId: submissionId,
      reason: reason,
      part: part,
    ),
  );
}
