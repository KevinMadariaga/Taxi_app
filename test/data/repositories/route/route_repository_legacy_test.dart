import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/data/repositories/route/route_repository_legacy.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(setupFirebaseForTests);
  const a = Coordinates(1, 1), b = Coordinates(2, 2);

  test('traceRoad nunca inventa una ruta', () async {
    final empty = RouteRepositoryLegacy(roadPolyline: (_, _) async => []);
    expect(await empty.traceRoad(a, b), isA<Error<List<Coordinates>>>());
    final broken = RouteRepositoryLegacy(
      roadPolyline: (_, _) async => throw Exception('sin red'),
    );
    expect(await broken.traceRoad(a, b), isA<Error<List<Coordinates>>>());
  });

  test('traceRoad devuelve la ruta real', () async {
    final repo = RouteRepositoryLegacy(
      roadPolyline: (from, to) async => [from, const LatLng(1.5, 1), to],
    );
    final result = await repo.traceRoad(a, b);
    expect((result as Ok<List<Coordinates>>).value, hasLength(3));
  });
}
