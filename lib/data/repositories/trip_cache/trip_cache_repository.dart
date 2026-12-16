import 'package:taxi_app/domain/models/route_info.dart';

/// Lo que se guarda del viaje en el teléfono: para reabrirlo si la app se
/// cierra, y para mostrar el mapa antes de que responda la red. Nunca falla.
abstract class TripCacheRepository {
  /// Al abrir la app con este viaje en curso, vuelve a su pantalla.
  Future<void> screenOpened({required bool asDriver});

  /// El viaje con que se cerró la app y la pantalla que tenía abierta, si
  /// alguna. [asDriver]: rol actual, por si lo guardó una versión vieja.
  Future<({String? tripId, bool? asDriver})> last({required bool asDriver});

  /// El viaje que se reabre si la app se cierra. Se puede llamar con cada
  /// cambio: si ya es el guardado no escribe.
  Future<void> remember(String tripId);

  /// El viaje terminó: borra todo lo suyo.
  Future<void> forget(String tripId);

  Future<RouteInfo?> readRoute(String tripId);

  Future<void> saveRoute(String tripId, RouteInfo route);
}
