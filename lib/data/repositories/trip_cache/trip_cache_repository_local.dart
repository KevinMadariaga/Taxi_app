import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/data/services/trip/trip_route_cache_service.dart';
import 'package:taxi_app/domain/models/route_info.dart';

import 'trip_cache_repository.dart';

class TripCacheRepositoryLocal implements TripCacheRepository {
  TripCacheRepositoryLocal({
    required TripRouteCacheService routes,
    required SessionCacheService session,
  }) : _routes = routes,
       _session = session;

  final TripRouteCacheService _routes;
  final SessionCacheService _session;
  String? _lastRemembered;

  Future<T?> _quiet<T>(Future<T?> Function() action) async {
    try {
      return await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'trip_cache');
      return null;
    }
  }

  @override
  Future<void> screenOpened({required bool asDriver}) {
    // Pudieron borrarlo desde fuera (al cerrar sesión): se vuelve a escribir.
    _lastRemembered = null;
    return _quiet(
      () => _session.writeActiveTripScreen(
        asDriver ? 'viaje_conductor' : 'viaje_cliente',
      ),
    );
  }

  @override
  Future<({String? tripId, bool? asDriver})> last({
    required bool asDriver,
  }) async {
    var tripId = await _quiet(_session.readActiveTrip) ?? '';
    if (tripId.isEmpty) {
      tripId =
          await _quiet(() => _session.readLegacyTrip(asDriver: asDriver)) ?? '';
    }
    final screen = await _quiet(_session.readActiveTripScreen);
    return (
      tripId: tripId.isEmpty ? null : tripId,
      asDriver: switch (screen) {
        'viaje_conductor' || 'driver_trip' || 'ruta_destino' => true,
        'viaje_cliente' || 'trip_tracking' || 'ruta_cliente_destino' => false,
        _ => null,
      },
    );
  }

  @override
  Future<void> remember(String tripId) async {
    // Llega un cambio por cada punto del GPS, siempre del mismo viaje.
    if (tripId == _lastRemembered) return;
    _lastRemembered = tripId;
    await _quiet(() => _session.writeActiveTrip(tripId));
  }

  @override
  Future<void> forget(String tripId) async {
    _lastRemembered = null;
    await _quiet(_session.clearActiveTrip);
    await _quiet(() => _routes.clear(tripId));
  }

  @override
  Future<RouteInfo?> readRoute(String tripId) =>
      _quiet(() => _routes.read(tripId));

  @override
  Future<void> saveRoute(String tripId, RouteInfo route) =>
      _quiet(() => _routes.write(tripId, route));
}
