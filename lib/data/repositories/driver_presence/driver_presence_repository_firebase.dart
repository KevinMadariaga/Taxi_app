import 'package:taxi_app/data/services/driver_presence/connected_drivers_firestore_service.dart';
import 'package:taxi_app/domain/models/nearby_driver.dart';

import 'driver_presence_repository.dart';

class DriverPresenceRepositoryFirebase implements DriverPresenceRepository {
  DriverPresenceRepositoryFirebase({
    required ConnectedDriversFirestoreService service,
  }) : _service = service;

  final ConnectedDriversFirestoreService _service;

  @override
  Stream<List<NearbyDriver>> watchAvailableDrivers() =>
      _service.watchAvailable();
}
