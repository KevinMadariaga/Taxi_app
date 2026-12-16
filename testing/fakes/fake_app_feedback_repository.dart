import 'package:taxi_app/data/repositories/app_feedback/app_feedback_repository.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [AppFeedbackRepository] en memoria.
class FakeAppFeedbackRepository implements AppFeedbackRepository {
  /// Si toca preguntar al terminar el viaje.
  bool turn = false;
  bool fail = false;
  final sent = <({int stars, String message, bool asDriver})>[];

  @override
  Future<bool> takeTurn({required bool asDriver}) async => turn;

  @override
  Future<Result<void>> send({
    required String userId,
    required bool asDriver,
    required int stars,
    required String message,
  }) async {
    if (fail) return const Result.error(AppException('No se pudo enviar.'));
    sent.add((stars: stars, message: message, asDriver: asDriver));
    return const Result.ok(null);
  }
}
