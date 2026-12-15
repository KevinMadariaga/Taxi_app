import 'dart:convert';

import 'package:taxi_app/core/helpers/session_helper.dart';
import 'package:taxi_app/core/services/route_cache_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/trip/trip_route_cache_service.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';

import 'trip_cache_repository.dart';

// ponytail: `RouteCacheService` y `SessionHelper` (core) los lee el arranque
// (`initial_screen_resolver`); se traen aquí al migrar esa restauración.
class TripCacheRepositoryLocal implements TripCacheRepository {
  TripCacheRepositoryLocal({required TripRouteCacheService routes})
    : _routes = routes;

  final TripRouteCacheService _routes;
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
