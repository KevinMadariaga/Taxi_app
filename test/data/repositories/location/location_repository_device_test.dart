import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/repositories/location/location_repository_device.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _BrokenDevice extends DeviceLocationService {
  @override
  Future<Coordinates?> currentPosition() => throw Exception('gps');

  @override
  Future<Coordinates?> readLastKnown() => throw Exception('prefs');

  @override
  Future<String> addressFor(Coordinates position) => throw Exception('sin red');
}

void main() {
  // ErrorReporter usa Crashlytics, que necesita una app de Firebase.
  setUpAll(setupFirebaseForTests);

  test(
    'si el teléfono falla, la pantalla recibe null o el texto genérico',
    () async {
      final repo = LocationRepositoryDevice(service: _BrokenDevice());
      expect(await repo.currentPosition(), isNull);
      expect(await repo.lastKnownPosition(), isNull);
      expect(await repo.addressFor(const Coordinates(1, 2)), textoSinDireccion);
    },
  );
}
