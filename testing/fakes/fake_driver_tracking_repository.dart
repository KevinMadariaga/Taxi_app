import 'dart:async';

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

  final gps = StreamController<Coordinates>.broadcast();

  @override
  Stream<Coordinates> get positions => gps.stream;

  @override
  TripTracking open({required String tripId}) => this;

  /// Con qué ritmo quedó la última vez.
  bool? onBoard;

  /// Veces que se apagó.
  int stops = 0;

  @override
  Future<Result<void>> start({bool onBoard = false}) async {
    if (fail) return const Result.error(AppException('Revisa el GPS.'));
    this.onBoard = onBoard;
    active = true;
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
  Future<void> stop() async {
    stops++;
    active = false;
  }

  @override
  Future<void> sendSimulated(Coordinates position) async {}
}
