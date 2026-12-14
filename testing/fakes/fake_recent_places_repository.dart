import 'package:taxi_app/data/repositories/recent_places/recent_places_repository.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

/// [RecentPlacesRepository] en memoria.
class FakeRecentPlacesRepository implements RecentPlacesRepository {
  FakeRecentPlacesRepository({List<RecentPlace>? places})
    : places = places ?? [];

  final List<RecentPlace> places;

  @override
  Future<Result<List<RecentPlace>>> getRecent() async =>
      Result.ok(List.of(places));

  @override
  Future<Result<void>> add(RecentPlace place) async {
    places
      ..removeWhere((p) => p.position == place.position)
      ..insert(0, place);
    return const Result.ok(null);
  }
}
