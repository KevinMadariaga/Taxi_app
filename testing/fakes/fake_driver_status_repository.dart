import 'dart:async';

import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [DriverStatusRepository] en memoria. Al escuchar emite el último valor.
class FakeDriverStatusRepository implements DriverStatusRepository {
  FakeDriverStatusRepository({
    this.status = DriverStatus.empty,
    this.program = CommissionProgram.none,
  });

  DriverStatus status;
  CommissionProgram program;

  /// Conductores con un cobro por revisar.
  List<String> pendingReview = const [];

  /// "N conductores sin tarjeta aprobada".
  int missingCards = 0;

  /// Si no es `null`, [activateProgram], [terminateMemberships] y
  /// [setCardRequirement] fallan con este error.
  AppException? error;
  int activations = 0;
  int terminations = 0;

  /// Valores pedidos a [setCardRequirement], en orden.
  final cardRequirementCalls = <bool>[];

  final _pendingReview = StreamController<List<String>>.broadcast();

  void emitPendingReview(List<String> value) =>
      _pendingReview.add(pendingReview = value);
  final _statuses = StreamController<DriverStatus>.broadcast();
  final _programs = StreamController<CommissionProgram>.broadcast();

  void emit(DriverStatus value) => _statuses.add(status = value);

  /// Falla [watch] (sin red, sin permiso).
  void emitError(Object error) => _statuses.addError(error);

  void emitProgram(CommissionProgram value) => _programs.add(program = value);

  @override
  Stream<DriverStatus> watch(String uid) async* {
    yield status;
    yield* _statuses.stream;
  }

  @override
  Stream<CommissionProgram> watchProgram() async* {
    yield program;
    yield* _programs.stream;
  }

  @override
  Stream<List<String>> watchPendingReview() async* {
    yield pendingReview;
    yield* _pendingReview.stream;
  }

  /// Como el servidor: registra el instante una sola vez.
  @override
  Future<Result<void>> activateProgram() async {
    final e = error;
    if (e != null) return Result.error(e);
    activations++;
    if (program.startsAt == null) {
      emitProgram(
        CommissionProgram(
          startsAt: DateTime.now(),
          membershipEndedAt: program.membershipEndedAt,
          requiresCard: program.requiresCard,
        ),
      );
    }
    return const Result.ok(null);
  }

  /// Como el servidor: con la comisión activa o ya terminadas, no escribe.
  @override
  Future<Result<void>> terminateMemberships() async {
    final e = error;
    if (e != null) return Result.error(e);
    terminations++;
    if (program.startsAt == null && program.membershipEndedAt == null) {
      emitProgram(
        CommissionProgram(
          membershipEndedAt: DateTime.now(),
          requiresCard: program.requiresCard,
        ),
      );
    }
    return const Result.ok(null);
  }

  /// Cuentas validadas de [watchVerified].
  Map<String, DriverStatus> verified = const {};
  final _verified = StreamController<Map<String, DriverStatus>>.broadcast();

  void emitVerified(Map<String, DriverStatus> value) =>
      _verified.add(verified = value);

  @override
  Stream<Map<String, DriverStatus>> watchVerified() async* {
    yield verified;
    yield* _verified.stream;
  }

  @override
  Stream<int> watchMissingCards() async* {
    yield missingCards;
  }

  /// Como el servidor: si no falla, la exigencia cambia y se emite.
  @override
  Future<Result<void>> setCardRequirement(bool on) async {
    final e = error;
    if (e != null) return Result.error(e);
    cardRequirementCalls.add(on);
    emitProgram(
      CommissionProgram(
        startsAt: program.startsAt,
        membershipEndedAt: program.membershipEndedAt,
        requiresCard: on,
      ),
    );
    return const Result.ok(null);
  }
}
