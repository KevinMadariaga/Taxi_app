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

  @override
  Future<Coordinates?> lastKnownPosition() async => lastKnown;

  @override
  Future<void> rememberPosition(Coordinates position) async =>
      lastKnown = position;

  @override
  Future<String> addressFor(Coordinates position) async => address;
}
