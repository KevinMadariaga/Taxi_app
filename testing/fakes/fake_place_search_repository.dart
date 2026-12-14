import 'package:taxi_app/data/repositories/place_search/place_search_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

/// [PlaceSearchRepository] en memoria: filtra [places] por nombre y
/// resuelve con [resolved] los que no traen coordenadas.
class FakePlaceSearchRepository implements PlaceSearchRepository {
  FakePlaceSearchRepository({List<PlaceSuggestion>? places, this.resolved})
    : places = places ?? [];

  final List<PlaceSuggestion> places;
  Coordinates? resolved;
  final queries = <String>[];

  @override
  Future<Result<List<PlaceSuggestion>>> search(String query) async {
    queries.add(query);
    final q = query.toLowerCase();
    return Result.ok(
      places.where((p) => p.name.toLowerCase().contains(q)).toList(),
    );
  }

  @override
  Future<Result<Coordinates?>> resolve(PlaceSuggestion suggestion) async =>
      Result.ok(suggestion.position ?? resolved);

  /// Lo que devuelve [positionFromText] (`null` = el texto no trae nada).
  Coordinates? pasted;

  @override
  Future<Result<Coordinates?>> positionFromText(String text) async =>
      Result.ok(pasted);
}
