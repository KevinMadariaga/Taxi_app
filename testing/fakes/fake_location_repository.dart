import 'dart:async';

import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// [LocationRepository] en memoria.
class FakeLocationRepository implements LocationRepository {
  FakeLocationRepository({this.gps, this.lastKnown, this.address = 'Calle 1'});

  /// Lo que "responde el GPS" (`null` = sin permiso o sin señal).
  Coordinates? gps;
  Coordinates? lastKnown;
  String address;
  bool serviceEnabled = true;
  bool permissionGranted = true;

  /// Lo que responde el diálogo del sistema al pedir permiso.
  bool grantOnRequest = true;
  int settingsOpened = 0;

  /// Veces que se pidió posición al GPS.
  int gpsRequests = 0;

  @override
  Future<bool> isServiceEnabled() async => serviceEnabled;

  @override
  Future<bool> hasPermission() async => permissionGranted;

  @override
  Future<bool> requestPermission() async => permissionGranted = grantOnRequest;

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<Coordinates?> currentPosition() async {
    gpsRequests++;
    return gps;
  }

  /// Puntos que emite [watchPosition].
  final moves = StreamController<Coordinates>.broadcast();

  @override
  Stream<Coordinates> watchPosition() => moves.stream;

  bool backgroundGranted = true;

  /// Lo que responde el sistema al pedir "siempre".
  bool grantBackgroundOnRequest = true;
  int appSettingsOpened = 0;
  int batteryRequests = 0;

  @override
  Future<Coordinates?> currentDriverPosition() => currentPosition();

  /// La que el teléfono ya conocía.
  Coordinates? recent;

  @override
  Future<Coordinates?> recentDriverPosition() async => recent;

  @override
  Future<bool> hasBackgroundPermission() async => backgroundGranted;

  @override
  Future<bool> requestBackgroundPermission() async =>
      // Como el sistema: sin la normal no concede "siempre".
      backgroundGranted = permissionGranted && grantBackgroundOnRequest;

  @override
  Future<void> openAppSettings() async => appSettingsOpened++;

  @override
  Future<void> requestUnrestrictedBattery() async => batteryRequests++;

  @override
  Future<Coordinates?> lastKnownPosition() async => lastKnown;

  @override
  Future<void> rememberPosition(Coordinates position) async =>
      lastKnown = position;

  @override
  Future<String> addressFor(Coordinates position) async => address;
}
