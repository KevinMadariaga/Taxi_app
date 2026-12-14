import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/location/location_repository_device.dart';
import 'package:taxi_app/data/services/location/device_location_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

import 'test_helpers/firebase_test_setup.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupFirebaseForTests);

  group('esPlusCode', () {
    test('reconoce Plus Codes, solos o con localidad', () {
      expect(esPlusCode('7GJ3+X4'), isTrue);
      expect(esPlusCode('7GJ3+X4 Ocaña'), isTrue);
      expect(esPlusCode('CFGH+2Q, Norte de Santander'), isTrue);
    });

    test('no confunde direcciones normales', () {
      expect(esPlusCode('Cra. 10ª # 20-10'), isFalse);
      expect(esPlusCode('Barrio Santa Clara'), isFalse);
      expect(esPlusCode(''), isFalse);
      expect(esPlusCode(null), isFalse);
    });
  });

  // Sin plugin nativo de geocoding en tests la resolución falla: es el mismo
  // camino que sin red en el teléfono.
  test('si no se resuelve la dirección no se muestran coordenadas', () async {
    final texto = await LocationRepositoryDevice(
      service: DeviceLocationService(),
    ).addressFor(const Coordinates(8.230462, -73.346230));
    expect(texto, textoSinDireccion);
    expect(texto, isNot(contains('8.23')));
  });
}
