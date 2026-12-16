import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/driver_pause/driver_pause_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_pause_repository.dart';

class DriverPauseRepositoryFirebase implements DriverPauseRepository {
  DriverPauseRepositoryFirebase({required DriverPauseFirestoreService service})
    : _service = service;

  final DriverPauseFirestoreService _service;

  @override
  Stream<DriverPause> watch(String driverId) =>
      _service.watch(driverId).handleError((Object _) {});

  @override
  Future<String?> cancelWarning(String driverId, DateTime now) async {
    try {
      return (await _service.get(driverId)).cancelWarning(now);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Result<void>> pauseUntil(
    String driverId,
    DateTime until, {
    required String adminId,
  }) async {
    try {
      await _service
          .setUntil(driverId, until, adminId: adminId)
          .timeout(const Duration(seconds: 40));
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_pause: pausar');
      return const Result.error(
        AppException('No se pudo guardar. Revisa tu conexión.'),
      );
    }
  }
}
