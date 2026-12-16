import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/app_feedback/app_feedback_service.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'app_feedback_repository.dart';

class AppFeedbackRepositoryFirebase implements AppFeedbackRepository {
  AppFeedbackRepositoryFirebase({required AppFeedbackService service})
    : _service = service;

  final AppFeedbackService _service;

  @override
  Future<bool> takeTurn({required bool asDriver}) async {
    try {
      final count = await _service.countTrip(asDriver: asDriver);
      return count == 1 || count % 3 == 0;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'app_feedback: contar');
      return false;
    }
  }

  @override
  Future<Result<void>> send({
    required String userId,
    required bool asDriver,
    required int stars,
    required String message,
  }) async {
    try {
      // Sin red queda guardada en el teléfono y sale después.
      await _service
          .send(
            userId: userId,
            asDriver: asDriver,
            stars: stars,
            message: message,
          )
          .timeout(const Duration(seconds: 8), onTimeout: () {});
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'app_feedback: enviar');
      return const Result.error(
        AppException('No se pudo enviar. Intenta de nuevo.'),
      );
    }
  }
}
