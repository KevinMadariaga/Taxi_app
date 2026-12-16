import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';

/// Lo que se guarda del viaje en el teléfono: para reabrirlo si la app se
/// cierra, y para mostrar el mapa antes de que responda la red. Nunca falla.
abstract class TripCacheRepository {
  /// Al abrir la app con este viaje en curso, vuelve a su pantalla.
  Future<void> screenOpened({required bool asDriver});

  /// El viaje con que se cerró la app y la pantalla que tenía abierta, si
  /// alguna. [asDriver]: rol actual, por si lo guardó una versión vieja.
  Future<({String? tripId, bool? asDriver})> last({required bool asDriver});

  /// Guarda los datos con que se reabre [trip]. Se puede llamar con cada
  /// cambio: si no hay nada nuevo no escribe.
  Future<void> remember(Trip trip, {required bool asDriver});

  /// El viaje terminó: borra todo lo suyo.
  Future<void> forget(String tripId);

  Future<RouteInfo?> readRoute(String tripId);

  Future<void> saveRoute(String tripId, RouteInfo route);
}
