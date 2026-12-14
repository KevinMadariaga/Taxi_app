import 'package:taxi_app/domain/models/connected_driver.dart';

/// Conductores conectados (`conductores_conectados`).
abstract class DriverPresenceRepository {
  /// Los que dieron señal de vida en la última hora, en vivo. La frescura
  /// fina la evalúa quien los muestra: un filtro fijado aquí envejecería con
  /// la pantalla abierta.
  Stream<List<ConnectedDriver>> watch();
}
