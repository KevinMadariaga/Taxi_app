import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Datos de un favorito nuevo.
typedef NewFavorite = ({String name, String address, Coordinates position});

/// Estado del inicio del cliente: nombre, ubicación y favoritos.
class ClientHomeViewModel extends ChangeNotifier {
  ClientHomeViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
    required LocationRepository location,
    required FavoritePlacesRepository favorites,
    String? initialUserId,
  }) : _auth = auth,
       _users = users,
       _session = session,
       _location = location,
       _favorites = favorites,
       _initialUserId = initialUserId {
    load = Command0<void>(_load)..addListener(notifyListeners);
    refreshLocation = Command0<void>(() => _refreshLocation(force: false))
      ..addListener(notifyListeners);
    forceRefreshLocation = Command0<void>(() => _refreshLocation(force: true))
      ..addListener(notifyListeners);
    loadFavorites = Command0<void>(_loadFavorites)
      ..addListener(notifyListeners);
    addFavorite = Command1<String, NewFavorite>(_addFavorite)
      ..addListener(notifyListeners);
    removeFavorite = Command1<void, String>(_removeFavorite)
      ..addListener(notifyListeners);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;
  final LocationRepository _location;
  final FavoritePlacesRepository _favorites;
  final String? _initialUserId;

  /// Por debajo de esto la posición del GPS se considera la misma: no se
  /// muestra "Buscando ubicación" ni se recarga el mapa.
  static const locationChangeMeters = 35.0;

  /// Nombre, último nombre guardado y favoritos.
  late final Command0<void> load;

  /// Muestra la última ubicación guardada y luego pide el GPS.
  late final Command0<void> refreshLocation;

  /// Como [refreshLocation] pero siempre actualiza (tras mucho tiempo en
  /// segundo plano el cliente pudo moverse).
  late final Command0<void> forceRefreshLocation;

  late final Command0<void> loadFavorites;

  /// Devuelve el id del favorito creado y recarga la lista.
  late final Command1<String, NewFavorite> addFavorite;

  late final Command1<void, String> removeFavorite;

  String _clientName = 'Cliente';
  String get clientName => _clientName;

  String? get clientId => _auth.currentUserId ?? _initialUserId;

  Coordinates? _currentLocation;
  Coordinates? get currentLocation => _currentLocation;

  /// Buscando una ubicación distinta a la mostrada (muestra el aviso).
  bool _locating = false;
  bool get isLocating => _locating;

  /// La última actualización trajo una ubicación nueva (para el aviso
  /// "Ubicación encontrada").
  bool _locationChanged = false;
  bool get locationWasUpdated => _locationChanged;

  List<FavoritePlace> _favoritePlaces = const [];
  List<FavoritePlace> get favorites => _favoritePlaces;

  bool get isLoadingFavorites => loadFavorites.running;

  Future<String> addressFor(Coordinates position) =>
      _location.addressFor(position);

  // Diálogos de GPS y permiso: la vista los muestra, esto solo consulta.
  Future<bool> isLocationServiceEnabled() => _location.isServiceEnabled();
  Future<bool> hasLocationPermission() => _location.hasPermission();
  Future<bool> requestLocationPermission() => _location.requestPermission();
  Future<void> openLocationSettings() => _location.openSettings();

  bool _disposed = false;
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<Result<void>> _load() async {
    _nameSub ??= _session.cachedNameChanges.listen((name) {
      _clientName = name;
      _notify();
    });

    final cached = await _session.cachedName();
    if (cached != null) {
      _clientName = cached;
      _notify();
    }

    final uid = clientId;
    if (uid != null) {
      // El nombre de Firestore es el que editó el usuario: manda sobre la
      // caché. Sin red se queda el guardado.
      if (await _users.getUser(uid) case Ok(:final value?)) {
        final name = value.firstName.trim();
        if (name.isNotEmpty) {
          _clientName = name;
          await _session.cacheName(name);
          _notify();
        }
      }
    }
    return _loadFavorites();
  }

  Future<Result<void>> _refreshLocation({required bool force}) async {
    _locationChanged = false;
    final cached = force ? null : await _location.lastKnownPosition();
    if (cached != null && _currentLocation == null) {
      _currentLocation = cached;
      _notify();
    }

    final gps = await _location.currentPosition();
    if (gps == null || _disposed) return const Result.ok(null);

    final shown = cached ?? _currentLocation;
    final isNew =
        force || shown == null || shown.distanceTo(gps) > locationChangeMeters;
    final position = isNew ? gps : shown;

    if (isNew) {
      _locating = true;
      _notify();
      _currentLocation = gps;
      await _location.rememberPosition(gps);
      _locationChanged = true;
      _locating = false;
      _notify();
    } else {
      _currentLocation = shown;
    }

    // Sin `await`: sin red, Firestore no confirma hasta que vuelve la
    // conexión y la pantalla se quedaba en "Buscando ubicación".
    final uid = clientId;
    if (uid != null) unawaited(_users.updateLocation(uid, position));
    return const Result.ok(null);
  }

  Future<Result<void>> _loadFavorites() async {
    if (clientId == null) return const Result.ok(null);
    final result = await _favorites.getAll();
    if (result case Ok(:final value)) {
      _favoritePlaces = List.unmodifiable(value);
      _notify();
      return const Result.ok(null);
    }
    return Result.error((result as Error).error);
  }

  Future<Result<String>> _addFavorite(NewFavorite place) async {
    final result = await _favorites.add(
      name: place.name,
      address: place.address,
      position: place.position,
    );
    if (result is Ok) await _loadFavorites();
    return result;
  }

  Future<Result<void>> _removeFavorite(String id) async {
    final result = await _favorites.remove(id);
    if (result is Ok) {
      _favoritePlaces = List.unmodifiable(
        _favoritePlaces.where((f) => f.id != id),
      );
      _notify();
    }
    return result;
  }

  StreamSubscription<String>? _nameSub;

  @override
  void dispose() {
    _disposed = true;
    _nameSub?.cancel();
    // Sin `dispose()` de los Command: si alguno sigue corriendo, su
    // `notifyListeners` final reventaría.
    for (final c in [
      load,
      refreshLocation,
      forceRefreshLocation,
      loadFavorites,
      addFavorite,
      removeFavorite,
    ]) {
      c.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
