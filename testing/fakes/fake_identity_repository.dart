import 'dart:async';
import 'dart:typed_data';

import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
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
      proposed: switch (review.submission.referencePath) {
        final p? => 'https://files/$p',
        null => null,
      },
      captures: [
        for (final p in review.submission.capturePaths) 'https://files/$p',
      ],
    ));
  }

  @override
  Future<Result<void>> approve({
    required String driverId,
    required String submissionId,
  }) => _run('approve:$driverId:$submissionId', null);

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
}
