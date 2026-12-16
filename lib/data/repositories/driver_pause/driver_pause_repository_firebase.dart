import 'package:taxi_app/data/services/driver_pause/driver_pause_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';

import 'driver_pause_repository.dart';

class DriverPauseRepositoryFirebase implements DriverPauseRepository {
  DriverPauseRepositoryFirebase({required DriverPauseFirestoreService service})
    : _service = service;

  final DriverPauseFirestoreService _service;

  @override
  Stream<DriverPause> watch(String driverId) =>
      _service.watch(driverId).handleError((Object _) {});

  @override
  Future<String?> cancelWarning(String driverId, DateTime now) async {
    try {
      return (await _service.get(driverId)).cancelWarning(now);
    } catch (_) {
      return null;
    }
  }
}
