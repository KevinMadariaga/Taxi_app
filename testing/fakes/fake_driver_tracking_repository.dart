import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [DriverTrackingRepository] sin GPS: es su propio [TripTracking].
class FakeDriverTrackingRepository
    implements DriverTrackingRepository, TripTracking {
  bool fail = false;

  /// Puntos sueltos enviados al volver a la app.
  int currentSent = 0;

  @override
  bool active = false;

  @override
  TripTracking open({required String driverId, required String tripId}) => this;

  @override
  Future<Result<void>> start() async {
    if (fail) return const Result.error(AppException('Revisa el GPS.'));
    active = true;
    return const Result.ok(null);
  }

  @override
  Future<void> sendCurrent() async => currentSent++;

  @override
  Future<void> stop() async => active = false;

  @override
  Future<void> sendSimulated(Coordinates position) async {}
}
