import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:taxi_app/data/services/location/mock_location_detector.dart';

Position _posicion({required bool simulada}) => Position(
  latitude: 8.24,
  longitude: -73.35,
  timestamp: DateTime(2026, 9, 29),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
  isMocked: simulada,
);

void main() {
  late List<Object> reportes;
  late MockLocationDetector detector;

  setUp(() {
    reportes = [];
    detector = MockLocationDetector(
      report: (error, _, {reason}) => reportes.add(error),
    );
  });

  test('una ubicación real no se reporta', () {
    detector.check(_posicion(simulada: false), origin: 'tracking');
    expect(reportes, isEmpty);
  });

  test('una ubicación simulada se reporta a Crashlytics', () {
    detector.check(_posicion(simulada: true), origin: 'tracking');
    expect(reportes, hasLength(1));
    expect(reportes.single, isA<MockLocationDetected>());
  });

  test(
    'un solo reporte por origen aunque sigan llegando posiciones falsas',
    () {
      for (var i = 0; i < 5; i++) {
        detector.check(_posicion(simulada: true), origin: 'tracking');
      }
      detector.check(_posicion(simulada: true), origin: 'lectura puntual');
      expect(reportes, hasLength(2));
    },
  );
}
