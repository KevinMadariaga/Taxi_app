import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';

/// [TripCacheRepository] en memoria.
class FakeTripCacheRepository implements TripCacheRepository {
  RouteInfo? route;
  final remembered = <String>[];
  final forgotten = <String>[];

  ({String? tripId, bool? asDriver}) lastTrip = (tripId: null, asDriver: null);

  @override
  Future<({String? tripId, bool? asDriver})> last({
    required bool asDriver,
  }) async => lastTrip;

  @override
  Future<void> screenOpened({required bool asDriver}) async {}

  @override
  Future<void> remember(Trip trip, {required bool asDriver}) async =>
      remembered.add(trip.status);

  @override
  Future<void> forget(String tripId) async => forgotten.add(tripId);

  @override
  Future<RouteInfo?> readRoute(String tripId) async => route;

  @override
  Future<void> saveRoute(String tripId, RouteInfo route) async =>
      this.route = route;
}
