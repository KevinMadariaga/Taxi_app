import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/utils/result.dart';

/// Pausa del conductor, por cancelaciones o puesta por un administrador.
abstract class DriverPauseRepository {
  /// Emite [DriverPause.none] si nunca ha tenido. Si no se puede leer no emite:
  /// el servidor igual impide recibir y aceptar durante la pausa.
  Stream<DriverPause> watch(String driverId);

  /// Aviso para mostrar antes de cancelar un viaje, o `null`. Nunca falla.
  Future<String?> cancelWarning(String driverId, DateTime now);

  /// El administrador lo deja sin viajes hasta [until]; con la hora actual le
  /// quita la pausa. El error trae un mensaje para mostrar.
  Future<Result<void>> pauseUntil(
    String driverId,
    DateTime until, {
    required String adminId,
  });
}
