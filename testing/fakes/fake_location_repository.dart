import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// [LocationRepository] en memoria.
class FakeLocationRepository implements LocationRepository {
  FakeLocationRepository({this.gps, this.lastKnown, this.address = 'Calle 1'});

  /// Lo que "responde el GPS" (`null` = sin permiso o sin señal).
  Coordinates? gps;
  Coordinates? lastKnown;
  String address;

  @override
  Future<Coordinates?> currentPosition() async => gps;

  @override
  Future<Coordinates?> lastKnownPosition() async => lastKnown;

  @override
  Future<void> rememberPosition(Coordinates position) async =>
      lastKnown = position;

  @override
  Future<String> addressFor(Coordinates position) async => address;
}
