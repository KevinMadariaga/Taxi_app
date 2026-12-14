import 'package:taxi_app/caracteristicas/disponibilidad_conductores/datos/conductores_presentes_repository_impl.dart';
import 'package:taxi_app/caracteristicas/disponibilidad_conductores/dominio/conductores_presentes_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

import 'driver_presence_repository.dart';

// ponytail: delega en la lectura de `disponibilidad_conductores` (la misma
// que usa el aviso del detalle); se mueve a un service al migrar esa feature.
class DriverPresenceRepositoryLegacy implements DriverPresenceRepository {
  DriverPresenceRepositoryLegacy({ConductoresPresentesRepository? legacy})
    : _legacy = legacy ?? ConductoresPresentesRepositoryImpl();

  final ConductoresPresentesRepository _legacy;

  @override
  Stream<List<ConnectedDriver>> watch() => _legacy.watch().map(
    (list) => [
      for (final c in list)
        ConnectedDriver(
          position: Coordinates(c.lat, c.lng),
          isMoto: c.esMoto,
          seenAt: c.visto,
        ),
    ],
  );
}
