import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

import 'location_repository.dart';

class LocationRepositoryDevice implements LocationRepository {
  LocationRepositoryDevice({required DeviceLocationService service})
    : _service = service;

  final DeviceLocationService _service;

  Future<T> _safe<T>(Future<T> Function() action, T fallback) async {
    try {
      return await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'location_repository_device');
      return fallback;
    }
  }

  @override
  Future<bool> isServiceEnabled() => _safe(_service.isServiceEnabled, false);

  @override
  Future<bool> hasPermission() => _safe(_service.hasPermission, false);

  @override
  Future<bool> requestPermission() => _safe(_service.requestPermission, false);

  @override
  Future<void> openSettings() => _safe(_service.openSettings, null);

  @override
  Future<Coordinates?> currentPosition() =>
      _safe(_service.currentPosition, null);

  @override
  Stream<Coordinates> watchPosition() => _watch().handleError(
    (Object e, StackTrace st) =>
        ErrorReporter.report(e, st, reason: 'location: seguir posición'),
  );

  Stream<Coordinates> _watch() async* {
    if (await hasPermission()) yield* _service.watchPosition();
  }

  @override
  Future<Coordinates?> currentDriverPosition() =>
      _safe(_service.currentDriverPosition, null);

  @override
  Future<Coordinates?> recentDriverPosition() =>
      _safe(_service.recentDriverPosition, null);

  @override
  Future<bool> hasBackgroundPermission() =>
      _safe(_service.hasBackgroundPermission, false);

  @override
  Future<bool> requestBackgroundPermission() =>
      _safe(_service.requestBackgroundPermission, false);

  @override
  Future<void> openAppSettings() => _safe(_service.openAppSettings, null);

  @override
  Future<void> requestUnrestrictedBattery() =>
      _safe(_service.requestUnrestrictedBattery, null);

  @override
  Future<Coordinates?> lastKnownPosition() =>
      _safe(_service.readLastKnown, null);

  @override
  Future<void> rememberPosition(Coordinates position) =>
      _safe(() => _service.saveLastKnown(position), null);

  @override
  Future<String> addressFor(Coordinates position) =>
      _safe(() => _service.addressFor(position), textoSinDireccion);
}
