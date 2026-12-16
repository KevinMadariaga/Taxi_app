import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/favorite_places/favorite_places_firestore_service.dart';
import 'package:taxi_app/data/services/place_search/map_link_service.dart';
import 'package:taxi_app/data/services/place_search/place_search_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

import 'place_search_repository.dart';

class PlaceSearchRepositoryFirebase implements PlaceSearchRepository {
  PlaceSearchRepositoryFirebase({
    required FirebaseAuthService auth,
    required FavoritePlacesFirestoreService saved,
    required PlaceSearchService places,
    MapLinkService links = const MapLinkService(),
  }) : _auth = auth,
       _saved = saved,
       _places = places,
       _links = links;

  final FirebaseAuthService _auth;
  final FavoritePlacesFirestoreService _saved;
  final PlaceSearchService _places;
  final MapLinkService _links;

  /// Mismo círculo que usa el servidor para Places (`OCANA_CENTER` y
  /// `OCANA_RADIUS_METERS` en `functions/index.js`).
  static const ocanaCenter = Coordinates(8.2488503, -73.3471543);
  static const _ocanaRadiusMeters = 9000;

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }

  /// Lugares guardados primero, después los de Google. Si una de las dos
  /// falla, salen los de la otra.
  @override
  Future<Result<List<PlaceSuggestion>>> search(String query) async {
    final text = query.trim();
    if (text.isEmpty) return const Result.ok([]);
    final found = await Future.wait([
      _orEmpty(() => _searchSaved(text.toLowerCase())),
      _orEmpty(() => _places.search(text)),
    ]);
    return Result.ok([...found[0], ...found[1]]);
  }

  static Future<List<PlaceSuggestion>> _orEmpty(
    Future<List<PlaceSuggestion>> Function() source,
  ) async {
    try {
      return await source();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'place_search');
      return const [];
    }
  }

  Future<List<PlaceSuggestion>> _searchSaved(String text) async {
    final uid = _auth.currentUserId;
    if (uid == null) return const [];
    return [
      for (final place in await _saved.getAll(uid))
        if ('${place.name} ${place.address}'.toLowerCase().contains(text) &&
            _isInOcana(place.position))
          PlaceSuggestion(
            name: place.name.isEmpty ? place.address : place.name,
            address: place.address,
            position: place.position,
          ),
    ];
  }

  static bool _isInOcana(Coordinates? position) =>
      position == null ||
      ocanaCenter.distanceTo(position) <= _ocanaRadiusMeters;

  @override
  Future<Result<Coordinates?>> resolve(PlaceSuggestion suggestion) =>
      _guard(() async {
        if (suggestion.position case final position?) return position;
        final id = suggestion.placeId;
        return id == null ? null : await _places.details(id);
      });

  @override
  Future<Result<Coordinates?>> positionFromText(String text) =>
      _guard(() => _links.positionFrom(text));
}
