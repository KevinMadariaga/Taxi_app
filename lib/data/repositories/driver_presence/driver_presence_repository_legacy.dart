import 'package:taxi_app/caracteristicas/disponibilidad_conductores/datos/conductores_presentes_repository_impl.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/conductores_presentes_repository.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/driver_presence/driver_presence_firestore_service.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

import 'driver_presence_repository.dart';

// ponytail: delega en la lectura de `disponibilidad_conductores` (la misma
// que usa el aviso del detalle); se mueve a un service al migrar esa feature.
class DriverPresenceRepositoryLegacy implements DriverPresenceRepository {
  DriverPresenceRepositoryLegacy({
    ConductoresPresentesRepository? legacy,
    DriverPresenceFirestoreService? service,
  }) : _legacy = legacy ?? ConductoresPresentesRepositoryImpl(),
       _service = service ?? DriverPresenceFirestoreService();

  final ConductoresPresentesRepository _legacy;
  final DriverPresenceFirestoreService _service;

  @override
  Future<void> publish(
    String driverId, {
    required String? vehicleType,
    Coordinates? position,
  }) async {
    try {
      await _service.publish(
        driverId,
        vehicleType: vehicleType,
        position: position,
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_presence');
    }
  }

  @override
  Future<void> remove(String driverId) async {
    try {
      await _service.remove(driverId);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_presence: remove');
    }
  }

  @override
  Stream<List<ConnectedDriver>> watch() => _legacy.watch().map(
    (list) => [
      for (final c in list)
        ConnectedDriver(
          id: c.id,
          position: Coordinates(c.lat, c.lng),
          isMoto: c.esMoto,
          seenAt: c.visto,
        ),
    ],
  );
}
