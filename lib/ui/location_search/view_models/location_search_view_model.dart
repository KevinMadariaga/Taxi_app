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

/// Lugar elegido. Con `isCurrentLocation` se vuelve al GPS (que sigue
/// actualizándose; `position` puede ser `null` si aún no hay); con cualquier
/// otro, el punto queda fijo.
typedef PlacePick = ({
  Coordinates? position,
  String name,
  String address,
  bool isCurrentLocation,
});

typedef NewFavorite = ({String name, String address, Coordinates position});

/// Búsqueda de un lugar: texto, favoritos, ubicación actual, pegar una
/// ubicación, recientes y mapa. La usan "¿A dónde vamos?", "¿Dónde te
/// recogemos?" y el cambio de recogida o destino al confirmar el viaje.
class LocationSearchViewModel extends ChangeNotifier {
  LocationSearchViewModel({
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
    resolve = Command1<Coordinates?, PlaceSuggestion>(_placeSearch.resolve)
      ..addListener(notifyListeners);
    pastePosition = Command1<Coordinates?, String>(
      _placeSearch.positionFromText,
    )..addListener(notifyListeners);
    addFavorite = Command1<void, NewFavorite>(_addFavorite)
      ..addListener(notifyListeners);
    removeFavorite = Command1<void, String>(_removeFavorite)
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

  /// Coordenadas de un texto pegado (link de Maps o "lat, lng").
  late final Command1<Coordinates?, String> pastePosition;

  late final Command1<void, NewFavorite> addFavorite;

  /// Quita el favorito con ese id.
  late final Command1<void, String> removeFavorite;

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

  /// Resolviendo un lugar: la vista muestra la barra de progreso.
  bool get isBusy => _searching || resolve.running || pastePosition.running;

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

  Future<Result<void>> _addFavorite(NewFavorite place) async {
    final result = await _favoritesRepo.add(
      name: place.name,
      address: place.address,
      position: place.position,
    );
    switch (result) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        // En memoria y no recargando: el doc recién escrito no trae aún su
        // `createdAt` y una consulta inmediata no lo pondría primero.
        _favorites = [
          FavoritePlace(
            id: value,
            name: place.name,
            address: place.address,
            position: place.position,
          ),
          ..._favorites,
        ];
        _notify();
        return const Result.ok(null);
    }
  }

  Future<Result<void>> _removeFavorite(String id) async {
    final result = await _favoritesRepo.remove(id);
    if (result is Ok<void>) {
      _favorites = _favorites.where((f) => f.id != id).toList();
      _notify();
    }
    return result;
  }

  /// Guarda [pick] en los recientes. Sin esperar ni avisar si falla: es una
  /// comodidad, no debe frenar el viaje.
  void remember(PlacePick pick) {
    final position = pick.position;
    if (position == null || pick.isCurrentLocation) return;
    unawaited(
      _recentRepo.add(
        RecentPlace(name: pick.name, address: pick.address, position: position),
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    for (final c in [
      load,
      resolve,
      pastePosition,
      addFavorite,
      removeFavorite,
    ]) {
      c.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
