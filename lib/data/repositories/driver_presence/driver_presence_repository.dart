import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Conductores conectados (`conductores_conectados`).
abstract class DriverPresenceRepository {
  /// Los que dieron señal de vida en la última hora, en vivo. La frescura
  /// fina la evalúa quien los muestra: un filtro fijado aquí envejecería con
  /// la pantalla abierta.
  Stream<List<ConnectedDriver>> watch();

  /// Da señal de vida del conductor. Sin [position] no toca la publicada: es
  /// el caso del que está conectado pero quieto. Nunca falla; sin red queda
  /// en espera hasta que vuelva, así que la UI no debe esperarlo.
  Future<void> publish(
    String driverId, {
    required String? vehicleType,
    Coordinates? position,
  });

  /// Lo quita del mapa de los clientes: se desconectó o tomó un viaje. Como
  /// [publish], nunca falla y no hay que esperarlo.
  Future<void> remove(String driverId);
}
