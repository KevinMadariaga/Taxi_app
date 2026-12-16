import 'dart:async';

import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [DriverPauseRepository] en memoria.
class FakeDriverPauseRepository implements DriverPauseRepository {
  final _pauses = StreamController<DriverPause>.broadcast();
  String? warning;

  void emit(DriverPause pause) => _pauses.add(pause);

  @override
  Stream<DriverPause> watch(String driverId) => _pauses.stream;

  @override
  Future<String?> cancelWarning(String driverId, DateTime now) async => warning;

  bool fail = false;
  final pausedUntil = <DateTime>[];

  @override
  Future<Result<void>> pauseUntil(
    String driverId,
    DateTime until, {
    required String adminId,
  }) async {
    if (fail) return const Result.error(AppException('Revisa tu conexión.'));
    pausedUntil.add(until);
    return const Result.ok(null);
  }
}
