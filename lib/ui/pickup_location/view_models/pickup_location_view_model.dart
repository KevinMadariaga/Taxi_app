import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Punto de recogida elegido. Con `isCurrentLocation` se vuelve al GPS (que
/// sigue actualizándose; `position` puede ser `null` si aún no hay); con
/// cualquier otro punto, queda fijo hasta volver a cambiarlo.
typedef PickupSelection = ({
  Coordinates? position,
  String name,
  String address,
  bool isCurrentLocation,
});

typedef NewFavorite = ({String name, String address, Coordinates position});

/// Pantalla "¿Dónde te recogemos?": búsqueda, favoritos, ubicación actual,
/// recientes y mapa.
class PickupLocationViewModel extends ChangeNotifier {
  PickupLocationViewModel({
    required LocationRepository location,
    required FavoritePlacesRepository favorites,
    required RecentPlacesRepository recentPlaces,
    required PlaceSearchRepository placeSearch,
    Coordinates? currentLocation,
  }) : _location = location,
       _favoritesRepo = favorites,
       _recentRepo = recentPlaces,
       _placeSearch = placeSearch,
       _current = currentLocation {
    load = Command0<void>(_load)..addListener(notifyListeners);
    resolve = Command1<Coordinates?, PlaceSuggestion>(_resolve)
      ..addListener(notifyListeners);
    addFavorite = Command1<void, NewFavorite>(_addFavorite)
      ..addListener(notifyListeners);
  }

  final LocationRepository _location;
  final FavoritePlacesRepository _favoritesRepo;
  final RecentPlacesRepository _recentRepo;
  final PlaceSearchRepository _placeSearch;

  /// Espera tras la última tecla antes de buscar: cada búsqueda llama a
  /// Google Places (cuesta).
  static const searchDebounce = Duration(milliseconds: 350);

  late final Command0<void> load;

  /// Coordenadas de una sugerencia (las de Places llegan sin ellas).
  late final Command1<Coordinates?, PlaceSuggestion> resolve;

  late final Command1<void, NewFavorite> addFavorite;

  Coordinates? _current;
  Coordinates? get currentLocation => _current;

  String? _currentAddress;
  String? get currentAddress => _currentAddress;

  List<FavoritePlace> _favorites = const [];
  List<FavoritePlace> get favorites => _favorites;

  List<RecentPlace> _recent = const [];
  List<RecentPlace> get recentPlaces => _recent;

  String _query = '';
  String get query => _query;

  List<PlaceSuggestion> _suggestions = const [];
  List<PlaceSuggestion> get suggestions => _suggestions;

  bool _searching = false;
  bool get isSearching => _searching;

  Timer? _debounce;
  int _searchId = 0;
  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<Result<void>> _load() async {
    await Future.wait([
      _loadFavorites(),
      () async {
        if (await _recentRepo.getRecent() case Ok(:final value)) {
          _recent = value;
        }
      }(),
      () async {
        final here = _current ?? await _location.lastKnownPosition();
        if (here == null) return;
        _current = here;
        _currentAddress = await _location.addressFor(here);
      }(),
    ]);
    _notify();
    return const Result.ok(null);
  }

  Future<void> _loadFavorites() async {
    if (await _favoritesRepo.getAll() case Ok(:final value)) {
      _favorites = value.where((f) => f.position != null).toList();
    }
  }

  /// Busca con espera entre teclas; vacío vuelve a las secciones.
  void search(String text) {
    _query = text.trim();
    _debounce?.cancel();
    if (_query.isEmpty) {
      _searchId++;
      _suggestions = const [];
      _searching = false;
      _notify();
      return;
    }
    _searching = true;
    _notify();
    _debounce = Timer(searchDebounce, () => _runSearch(_query));
  }

  Future<void> _runSearch(String query) async {
    final id = ++_searchId;
    final result = await _placeSearch.search(query);
    // Llegó tarde: ya se escribió otra cosa.
    if (id != _searchId || _disposed) return;
    _suggestions = switch (result) {
      Ok(:final value) => value,
      Error() => const [],
    };
    _searching = false;
    _notify();
  }

  Future<Result<Coordinates?>> _resolve(PlaceSuggestion suggestion) =>
      _placeSearch.resolve(suggestion);

  Future<Result<void>> _addFavorite(NewFavorite place) async {
    final result = await _favoritesRepo.add(
      name: place.name,
      address: place.address,
      position: place.position,
    );
    if (result is Error<String>) return Result.error(result.error);
    await _loadFavorites();
    return const Result.ok(null);
  }

  Future<String> addressFor(Coordinates position) =>
      _location.addressFor(position);

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    for (final c in [load, resolve, addFavorite]) {
      c.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
