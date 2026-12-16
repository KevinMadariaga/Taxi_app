import 'dart:convert';

import 'package:taxi_app/core/helpers/session_helper.dart';
import 'package:taxi_app/core/services/route_cache_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/data/services/trip/trip_route_cache_service.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';

import 'trip_cache_repository.dart';

// ponytail: `RouteCacheService` y `SessionHelper` (core) los comparte el cierre
// de sesión; se traen aquí al migrarlo.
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
      () => SessionHelper.setActiveSolicitudScreen(
        asDriver ? 'viaje_conductor' : 'viaje_cliente',
      ),
    );
  }

  @override
  Future<({String? tripId, bool? asDriver})> last({
    required bool asDriver,
  }) async {
    var tripId = await _quiet(SessionHelper.getActiveSolicitud) ?? '';
    if (tripId.isEmpty) {
      tripId =
          await _quiet(() => _session.readLegacyTrip(asDriver: asDriver)) ?? '';
    }
    final screen = await _quiet(SessionHelper.getActiveSolicitudScreen);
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
  Future<void> remember(Trip trip, {required bool asDriver}) async {
    final data = asDriver
        ? RouteCacheData(
            solicitudId: trip.id,
            role: 'conductor',
            clientName: trip.client.name.isEmpty ? 'Cliente' : trip.client.name,
            clientAddress: trip.client.address,
            clientLat: trip.client.position?.latitude,
            clientLng: trip.client.position?.longitude,
            conductorId: trip.driver.id,
          )
        : RouteCacheData(
            solicitudId: trip.id,
            role: 'cliente',
            conductorName: trip.driver.name.isEmpty
                ? 'Conductor'
                : trip.driver.name,
            conductorPhotoUrl: trip.driver.photoUrl,
            conductorPlate: trip.driver.plate,
            conductorVehiclePhotoUrl: trip.driver.vehiclePhotoUrl,
          );
    // Llega un cambio por cada punto del GPS, casi siempre con lo mismo.
    final encoded = jsonEncode(data.toMap());
    if (encoded == _lastRemembered) return;
    _lastRemembered = encoded;
    await _quiet(() => RouteCacheService.saveForSolicitud(data));
  }

  @override
  Future<void> forget(String tripId) async {
    _lastRemembered = null;
    await _quiet(SessionHelper.clearActiveSolicitud);
    await _quiet(SessionHelper.clearActiveSolicitudScreen);
    await _quiet(() => RouteCacheService.clearSolicitud(tripId));
    await _quiet(() => _routes.clear(tripId));
  }

  @override
  Future<RouteInfo?> readRoute(String tripId) =>
      _quiet(() => _routes.read(tripId));

  @override
  Future<void> saveRoute(String tripId, RouteInfo route) =>
      _quiet(() => _routes.write(tripId, route));
}
