import 'package:taxi_app/domain/models/driver_pause.dart';

/// Pausa por cancelaciones del conductor.
abstract class DriverPauseRepository {
  /// Emite [DriverPause.none] si nunca ha tenido. Si no se puede leer no emite:
  /// el servidor igual impide recibir y aceptar durante la pausa.
  Stream<DriverPause> watch(String driverId);

  /// Aviso para mostrar antes de cancelar un viaje, o `null`. Nunca falla.
  Future<String?> cancelWarning(String driverId, DateTime now);
}
