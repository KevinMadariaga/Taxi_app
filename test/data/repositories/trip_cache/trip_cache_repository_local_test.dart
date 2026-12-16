import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository_local.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/data/services/trip/trip_route_cache_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';

import '../../../test_helpers/firebase_test_setup.dart';

// Las claves y el formato los usan apps ya instaladas y el arranque.
void main() {
  late TripCacheRepositoryLocal repo;

  setUpAll(setupFirebaseForTests);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    repo = TripCacheRepositoryLocal(
      routes: TripRouteCacheService(),
      session: SessionCacheService(),
    );
  });

  test('lee la ruta que guardó una versión anterior', () async {
    SharedPreferences.setMockInitialValues({
      'trip_cache_route_v1': jsonEncode({
        'distanceMeters': 1500.0,
        'etaSeconds': 200,
        'points': [
          {'lat': 4.6, 'lng': -74.0},
          {'lat': 4.7, 'lng': -74.1},
        ],
      }),
    });
    final route = await repo.readRoute('v1');
    expect(route!.distanceKm, 1.5);
    expect(route.points.last, const Coordinates(4.7, -74.1));
    expect(await repo.readRoute('otro'), isNull);
  });

  test('una ruta dañada no rompe nada', () async {
    SharedPreferences.setMockInitialValues({'trip_cache_route_v1': '{mal'});
    expect(await repo.readRoute('v1'), isNull);
  });

  test('recuerda el viaje con las claves del arranque y lo olvida', () async {
    const trip = Trip(
      id: 'v1',
      status: 'asignado',
      driver: TripParty(name: 'Juan', plate: 'ABC123'),
    );
    await repo.screenOpened(asDriver: false);
    await repo.remember(trip, asDriver: false);
    await repo.saveRoute(
      'v1',
      const RouteInfo(
        points: [Coordinates(4, -74), Coordinates(5, -74)],
        distanceKm: 2,
      ),
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('active_solicitud_id'), 'v1');
    expect(prefs.getString('active_solicitud_screen'), 'viaje_cliente');
    final saved = jsonDecode(prefs.getString('route_cache_v1')!) as Map;
    expect(saved['role'], 'cliente');
    expect(saved['conductorName'], 'Juan');
    expect(saved['conductorPlate'], 'ABC123');
    expect((await repo.readRoute('v1'))!.distanceKm, 2);

    await repo.forget('v1');
    expect(prefs.getKeys(), isEmpty);
  });

  test(
    'recuerda el viaje y la pantalla, también de versiones viejas',
    () async {
      Future<({String? tripId, bool? asDriver})> last(
        Map<String, Object> saved, {
        bool asDriver = false,
      }) {
        SharedPreferences.setMockInitialValues(saved);
        return repo.last(asDriver: asDriver);
      }

      expect(await last({}), (tripId: null, asDriver: null));
      expect(
        await last({
          'active_solicitud_id': 'v1',
          'active_solicitud_screen': 'viaje_conductor',
        }),
        (tripId: 'v1', asDriver: true),
      );
      expect(
        await last({
          'solicitud_progreso_v2': true,
          'active_solicitud_screen': 'trip_tracking',
        }),
        (tripId: 'v2', asDriver: false),
      );
      expect(await last({'conductor_solicitud_activa': 'v3'}, asDriver: true), (
        tripId: 'v3',
        asDriver: null,
      ));
    },
  );
}
