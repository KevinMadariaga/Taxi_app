import 'package:taxi_app/utils/result.dart';

/// "¿Qué opinas de Ride?", al terminar algunos viajes.
abstract class AppFeedbackRepository {
  /// Cuenta este viaje. `true` si en este toca preguntar: el primero y luego
  /// uno de cada tres. Nunca falla.
  Future<bool> takeTurn({required bool asDriver});

  Future<Result<void>> send({
    required String userId,
    required bool asDriver,
    required int stars,
    required String message,
  });
}
