import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/route/route_repository_firebase.dart';
import 'package:taxi_app/data/services/route/route_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

class _Service implements RouteService {
  _Service(this.points);
  final List<Coordinates>? points;

  @override
  Future<List<Coordinates>> roadPoints(
    Coordinates from,
    Coordinates to,
  ) async => points ?? (throw Exception('sin red'));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupFirebaseForTests);
  const a = Coordinates(8, -73), b = Coordinates(8.02, -73);

  test('sin puntos o con un fallo llega un error, no una excepción', () async {
    for (final points in [<Coordinates>[], null]) {
      final repo = RouteRepositoryFirebase(service: _Service(points));
      expect(await repo.traceRoad(a, b), isA<Error<List<Coordinates>>>());
      expect(await repo.trace(a, b), isA<Error<RouteInfo>>());
    }
  });

  test('la distancia es la de la ruta, no la de la línea recta', () async {
    const corner = Coordinates(8.01, -73.01);
    final repo = RouteRepositoryFirebase(
      service: _Service(const [a, corner, b]),
    );
    final route = (await repo.trace(a, b) as Ok<RouteInfo>).value;
    expect(route.points, [a, corner, b]);
    expect(
      route.distanceKm,
      closeTo((a.distanceTo(corner) + corner.distanceTo(b)) / 1000, 1e-9),
    );
  });

  test('lee el formato comprimido de Google', () {
    // Ejemplo de la documentación de Google.
    expect(RouteService.decodePolyline(r'_p~iF~ps|U_ulLnnqC_mqNvxq`@'), const [
      Coordinates(38.5, -120.2),
      Coordinates(40.7, -120.95),
      Coordinates(43.252, -126.453),
    ]);
  });
}
