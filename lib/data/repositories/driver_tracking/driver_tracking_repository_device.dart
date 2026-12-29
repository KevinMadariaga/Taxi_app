import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/data/services/location/driver_tracking_service.dart';
import 'package:taxi_app/data/services/trip/trip_firestore_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_tracking_repository.dart';

class DriverTrackingRepositoryDevice implements DriverTrackingRepository {
  DriverTrackingRepositoryDevice({
    required TripFirestoreService trips,
    required DeviceLocationService device,
    required BackgroundTrackingService oldService,
  }) : _trips = trips,
       _device = device,
       _oldService = oldService;

  final TripFirestoreService _trips;
  final DeviceLocationService _device;
  final BackgroundTrackingService _oldService;

  @override
  TripTracking open({required String tripId}) => TripTrackingDevice(
    gps: DriverTrackingService(tripId: tripId, trips: _trips, device: _device),
    oldService: _oldService,
  );
}

class TripTrackingDevice implements TripTracking {
  TripTrackingDevice({
    required DriverTrackingService gps,
    required BackgroundTrackingService oldService,
  }) : _gps = gps,
       _oldService = oldService;

  final DriverTrackingService _gps;
  final BackgroundTrackingService _oldService;

  /// Arrancar y parar van en fila: arrancar tarda lo que tarde el primer punto
  /// del GPS, y lo que pidan en medio se aplica al terminar.
  Future<void> _queue = Future.value();

  Future<T> _inOrder<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  bool get active => _gps.isTracking;

  @override
  Stream<Coordinates> get positions => _gps.positions;

  @override
  Future<Result<void>> start({bool onBoard = false}) => _inOrder(() async {
    try {
      await _gps.start(onBoard: onBoard);
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: iniciar');
      return const Result.error(
        AppException('Revisa el GPS y los permisos de ubicación.'),
      );
    }
  });

  @override
  Future<void> sendCurrent() async {
    try {
      await _gps.sendCurrent();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: punto suelto');
    }
  }

  @override
  Future<void> stop() => _inOrder(() async {
    try {
      await _gps.stop();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'driver_tracking: detener');
    }
    await _oldService.stop();
  });

  @override
  Future<void> sendSimulated(Coordinates position) =>
      _gps.sendPosition(position);
}
