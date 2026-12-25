import 'dart:async';
import 'dart:typed_data';

import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [IdentityRepository] en memoria. Al escuchar emite el último valor; cada
/// acción queda anotada en [calls] (`'submit'`, `'approve:d1:e1'`…).
class FakeIdentityRepository implements IdentityRepository {
  List<IdentityReview> pending = const [];
  final decisions = <String, List<IdentityDecision>>{};

  /// Si no es `null`, todas las acciones fallan con este error.
  AppException? error;
  final calls = <String>[];
  final submitted = <List<Uint8List>>[];

  /// Si no es `null`, [photoUrls] espera a que se complete: como Storage,
  /// que responde después de que la pantalla ya cargó lo demás.
  Completer<void>? photosGate;

  /// Lo que responde [approve]; por defecto, validada como conductor y
  /// activado.
  IdentityApproval approval = const IdentityApproval(
    identity: IdentityState.verified,
    role: AccountRole.driver,
    activated: true,
  );

  /// `config/clientes.exigirIdentidad`.
  bool clientRequirement = false;
  final _requirement = StreamController<bool>.broadcast();

  final _pending = StreamController<List<IdentityReview>>.broadcast();
  final _decisions = StreamController<void>.broadcast();

  void emitPending(List<IdentityReview> value) => _pending.add(pending = value);

  void emitDecisions(String driverId, List<IdentityDecision> value) {
    decisions[driverId] = value;
    _decisions.add(null);
  }

  Future<Result<T>> _run<T>(String call, T value) async {
    final e = error;
    if (e != null) return Result.error(e);
    calls.add(call);
    return Result.ok(value);
  }

  @override
  Future<Result<void>> consent(String version) =>
      _run('consent:$version', null);

  @override
  Stream<bool> watchClientRequirement() async* {
    yield clientRequirement;
    yield* _requirement.stream;
  }

  /// Como el servidor: si no falla, la llave cambia y se emite.
  @override
  Future<Result<void>> setClientRequirement(bool on) async {
    final result = await _run('requirement:$on', null);
    if (result is Ok) _requirement.add(clientRequirement = on);
    return result;
  }

  @override
  Future<Result<void>> submit({
    required String uid,
    required List<Uint8List> captures,
  }) {
    if (error == null) submitted.add(captures);
    return _run('submit', null);
  }

  @override
  Future<Result<void>> withdraw() => _run('withdraw', null);

  @override
  Stream<List<IdentityReview>> watchPending() async* {
    yield pending;
    yield* _pending.stream;
  }

  @override
  Stream<List<IdentityDecision>> watchDecisions(String driverId) async* {
    yield decisions[driverId] ?? const [];
    yield* _decisions.stream.map((_) => decisions[driverId] ?? const []);
  }

  @override
  Future<Result<ReviewPhotoUrls>> photoUrls(IdentityReview review) async {
    await photosGate?.future;
    return _run('photoUrls:${review.driverId}', (
      proposed: switch (review.submission?.referencePath) {
        final p? => 'https://files/$p',
        null => null,
      },
      captures: [
        for (final p in review.submission?.capturePaths ?? const <String>[])
          'https://files/$p',
      ],
    ));
  }

  @override
  Future<Result<CardPhotoUrls>> cardPhotoUrls(VehicleCard card) =>
      _run('cardPhotoUrls:${card.submissionId}', (
        front: 'https://files/${card.frontPath}',
        back: 'https://files/${card.backPath}',
      ));

  @override
  Future<Result<IdentityApproval>> approve({
    required String driverId,
    required String submissionId,
    required AccountRole seenRole,
  }) => _run('approve:$driverId:$submissionId', approval);

  /// El vehículo que mostró la última decisión de registro o tarjeta.
  Vehicle? vehicleSeen;

  Future<Result<void>> _decide(Vehicle? seen, String call, void value) {
    vehicleSeen = seen;
    return _run(call, value);
  }

  static String _seen(String? card) => card == null ? '' : ':tarjeta:$card';

  @override
  Future<Result<void>> reject({
    required String driverId,
    required String submissionId,
    required bool byPhotos,
    required String reason,
  }) => _run(
    'reject:$driverId:$submissionId:${byPhotos ? 'fotos' : 'datos'}',
    null,
  );

  @override
  Future<Result<void>> unlock(String driverId) =>
      _run('unlock:$driverId', null);

  @override
  Future<Result<void>> approveRegistration(
    String uid, {
    String? cardSeen,
    Vehicle? vehicleSeen,
  }) =>
      _decide(vehicleSeen, 'approveRegistration:$uid${_seen(cardSeen)}', null);

  @override
  Future<Result<void>> rejectRegistration(
    String uid, {
    Vehicle? vehicleSeen,
    required String reason,
    required RejectedPart part,
  }) =>
      _decide(vehicleSeen, 'rejectRegistration:$uid:${part.key}:$reason', null);

  @override
  Future<Result<void>> approveCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
  }) => _decide(vehicleSeen, 'approveCard:$uid:$type:$submissionId', null);

  @override
  Future<Result<void>> rejectCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
    required String reason,
    required RejectedPart part,
  }) => _decide(
    vehicleSeen,
    'rejectCard:$uid:$type:$submissionId:${part.key}:$reason',
    null,
  );
}
