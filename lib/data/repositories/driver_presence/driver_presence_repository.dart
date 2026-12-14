import 'package:taxi_app/domain/models/nearby_driver.dart';

/// Conductores conectados y disponibles, en vivo.
abstract class DriverPresenceRepository {
  /// Emite la lista completa en cada cambio. Quien escucha cancela al salir.
  Stream<List<NearbyDriver>> watchAvailableDrivers();
}
