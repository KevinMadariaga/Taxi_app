import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

void main() {
  test(
    'distanceTo: 0.001° de latitud ≈ 111 m (umbral de "ubicación nueva")',
    () {
      const a = Coordinates(4.6097, -74.0817);
      const b = Coordinates(4.6107, -74.0817);
      expect(a.distanceTo(b), closeTo(111.3, 0.5));
      expect(a.distanceTo(a), 0);
    },
  );

  test('igualdad por valor', () {
    expect(const Coordinates(1, 2), const Coordinates(1, 2));
    expect(const Coordinates(1, 2) == const Coordinates(2, 1), isFalse);
  });
}
