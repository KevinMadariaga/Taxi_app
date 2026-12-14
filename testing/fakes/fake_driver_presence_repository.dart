import 'dart:async';

import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/domain/models/nearby_driver.dart';

/// [DriverPresenceRepository] controlado por el test con [emit].
class FakeDriverPresenceRepository implements DriverPresenceRepository {
  final _drivers = StreamController<List<NearbyDriver>>.broadcast();

  bool get hasListener => _drivers.hasListener;

  void emit(List<NearbyDriver> drivers) => _drivers.add(drivers);

  void emitError(Object error) => _drivers.addError(error);

  @override
  Stream<List<NearbyDriver>> watchAvailableDrivers() => _drivers.stream;
}
