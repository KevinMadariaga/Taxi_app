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
  TripTracking open({required String tripId}) => this;

  /// Con qué modo se encendió la última vez.
  bool? background;

  @override
  Future<Result<void>> start({bool background = true}) async {
    if (fail) return const Result.error(AppException('Revisa el GPS.'));
    if (active) return const Result.ok(null);
    active = true;
    this.background = background;
    return const Result.ok(null);
  }

  @override
  Future<void> sendCurrent() async {
    currentSent++;
    onSendCurrent?.call();
  }

  /// Lo que pasa al leer el GPS, como mover el viaje a la posición nueva.
  void Function()? onSendCurrent;

  @override
  Future<void> stop() async => active = false;

  @override
  Future<void> sendSimulated(Coordinates position) async {}
}
