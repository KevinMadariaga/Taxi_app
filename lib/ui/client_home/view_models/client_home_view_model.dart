import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/constants/app_constants.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Estado del inicio del cliente: nombre, ubicación, favoritos y lo que tiene
/// pendiente (viajes andando, calificación).
class ClientHomeViewModel extends ChangeNotifier {
  ClientHomeViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
    required LocationRepository location,
    required FavoritePlacesRepository favorites,
    required ExternalAppsRepository externalApps,
    required TripRepository trips,
    required TripRequestRepository requests,
    required SupportChatRepository support,
    required DriverStatusRepository status,
    required IdentityRepository identity,
    String? initialUserId,
  }) : _auth = auth,
       _status = status,
       _identity = identity,
       _users = users,
       _session = session,
       _location = location,
       _favorites = favorites,
       _externalApps = externalApps,
       _trips = trips,
       _requests = requests,
       _support = support,
       _initialUserId = initialUserId {
    load = Command0<void>(_load)..addListener(notifyListeners);
    refreshLocation = Command0<void>(() => _refreshLocation(force: false))
      ..addListener(notifyListeners);
    forceRefreshLocation = Command0<void>(() => _refreshLocation(force: true))
      ..addListener(notifyListeners);
    loadFavorites = Command0<void>(_loadFavorites)
      ..addListener(notifyListeners);
    removeFavorite = Command1<void, String>(_removeFavorite)
      ..addListener(notifyListeners);
    cancelPendingTrip = Command1(_requests.cancelPending);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;
  final LocationRepository _location;
  final FavoritePlacesRepository _favorites;
  final ExternalAppsRepository _externalApps;
  final TripRepository _trips;
  final TripRequestRepository _requests;
  final SupportChatRepository _support;
  final DriverStatusRepository _status;
  final IdentityRepository _identity;
  bool _watchingSupport = false;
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

  late final Command1<void, String> removeFavorite;

  /// Recibe el id del viaje.
  late final Command1<void, String> cancelPendingTrip;

  String _clientName = 'Cliente';
  String get clientName => _clientName;

  String? get clientId => _auth.currentUserId ?? _initialUserId;

  Coordinates? _currentLocation;

  /// Punto de recogida: el elegido a mano o el del GPS.
  Coordinates? get currentLocation => _currentLocation;

  /// Lo último que dijo el GPS (o el teléfono recordaba), aunque haya un
  /// punto elegido a mano: es la "Ubicación actual" al cambiar la recogida.
  Coordinates? _gpsLocation;
  Coordinates? get gpsLocation => _gpsLocation;

  /// Buscando una ubicación distinta a la mostrada (muestra el aviso).
  bool _locating = false;
  bool get isLocating => _locating;

  /// Nombre del punto de recogida elegido a mano; `null` = el del GPS.
  String? _manualPickupName;
  String? get manualPickupName => _manualPickupName;

  /// La última actualización trajo una ubicación nueva (para el aviso
  /// "Ubicación encontrada").
  bool _locationChanged = false;
  bool get locationWasUpdated => _locationChanged;

  List<FavoritePlace> _favoritePlaces = const [];
  List<FavoritePlace> get favorites => _favoritePlaces;

  bool get isLoadingFavorites => loadFavorites.running;

  /// Viaje programado o búsqueda con "Avísame" que siguen andando.
  List<PendingTrip> get pendingTrips => _pendingTrips;
  List<PendingTrip> _pendingTrips = const [];
  StreamSubscription<List<PendingTrip>>? _pendingSub;

  /// Identidad de la cuenta para la nota del inicio (004 RF-37); `null`
  /// mientras carga. Sin red queda la última conocida.
  IdentityState? get identityState => _identityState;
  IdentityState? _identityState;
  StreamSubscription<DriverStatus>? _identitySub;

  /// `config/clientes.exigirIdentidad`: cambia el texto de la nota.
  bool get identityRequired => _identityRequired;
  bool _identityRequired = false;
  StreamSubscription<bool>? _requirementSub;

  /// Último viaje terminado sin calificar; `null` si no hay o no se pudo
  /// consultar.
  Future<String?> unratedTripId() async {
    final uid = clientId;
    if (uid == null) return null;
    return switch (await _trips.findUnrated(uid, asDriver: false)) {
      Ok(:final value) => value,
      Error() => null,
    };
  }

  Future<String> addressFor(Coordinates position) =>
      _location.addressFor(position);

  /// Dirección de [position]: la ya resuelta si es la de la recogida, para
  /// que coordenadas y calle siempre sean del mismo punto.
  Future<String> pickupAddressFor(Coordinates position) async {
    if (position == _pickupAddressOf && _pickupAddress != null) {
      return _pickupAddress!;
    }
    return _location.addressFor(position);
  }

  // Diálogos de GPS y permiso: la vista los muestra, esto solo consulta.
  Future<bool> isLocationServiceEnabled() => _location.isServiceEnabled();
  Future<bool> hasLocationPermission() => _location.hasPermission();
  Future<bool> requestLocationPermission() => _location.requestPermission();
  Future<void> openLocationSettings() => _location.openSettings();

  /// `true` solo la primera vez que este cliente entra en este teléfono.
  Future<bool> shouldShowWelcome() async {
    final uid = clientId;
    return uid != null && await _session.takeFirstWelcome(uid);
  }

  /// `true` solo la primera vez: después queda el cuadro de Cuenta.
  Future<bool> shouldShowIdentityHint() async {
    final uid = clientId;
    return uid != null &&
        _identityState == IdentityState.unverified &&
        await _session.takeIdentityHint(uid);
  }

  /// Ya se ve la dirección que dio el GPS y no se está buscando otra.
  bool get canShowPickupHint =>
      _manualPickupName == null &&
      _pickupAddress != null &&
      !refreshLocation.running &&
      !forceRefreshLocation.running;

  /// Toca recordar que la recogida se puede cambiar (una vez al día).
  Future<bool> shouldShowPickupHint() => _session.takePickupHint();

  /// Chat de WhatsApp para negocios que quieren anunciarse.
  Future<bool> contactAdvertising(String message) => _externalApps.openWhatsApp(
    phone: AppConstants.whatsappContacto,
    message: message,
  );

  bool _disposed = false;
  void _notify() {
    if (_disposed) return;
    _resolvePickupAddress();
    notifyListeners();
  }

  /// Dirección del punto de recogida, resuelta en segundo plano cada vez que
  /// cambia: así "¿A dónde vamos?" navega sin esperar al geocoding.
  /// `null` mientras se resuelve o si falló.
  String? get pickupAddress => _pickupAddress;
  String? _pickupAddress;
  Coordinates? _pickupAddressOf;

  void _resolvePickupAddress() {
    final position = _currentLocation;
    if (position == null || position == _pickupAddressOf) return;
    _pickupAddressOf = position;
    _pickupAddress = null;
    _location
        .addressFor(position)
        .then(
          (address) {
            if (_disposed || _pickupAddressOf != position) return;
            final trimmed = address.trim();
            // Sin red llega el texto de reemplazo: no se guarda, y el próximo
            // cambio de estado lo vuelve a intentar.
            if (trimmed.isEmpty || trimmed == textoSinDireccion) {
              _pickupAddressOf = null;
              return;
            }
            _pickupAddress = trimmed;
            notifyListeners();
          },
          onError: (_) {
            if (_pickupAddressOf == position) _pickupAddressOf = null;
          },
        );
  }

  Future<Result<void>> _load() async {
    _nameSub ??= _session.cachedNameChanges.listen((name) {
      _clientName = name;
      _notify();
    });

    final uid = clientId;
    if (uid != null) {
      if (!_watchingSupport) {
        _watchingSupport = true;
        _support.watchReplies(uid);
      }
      _pendingSub ??= _requests.watchPending(uid).listen((trips) {
        _pendingTrips = trips;
        _notify();
      });
      _identitySub ??= _status.watch(uid).listen((value) {
        _identityState = value.identity;
        _notify();
      }, onError: (Object _) {});
      _requirementSub ??= _identity.watchClientRequirement().listen((on) {
        _identityRequired = on;
        _notify();
      }, onError: (Object _) {});
    }

    final cached = await _session.cachedName();
    if (cached != null) {
      _clientName = cached;
      _notify();
    }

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

  /// Fija la recogida en un punto elegido (el GPS deja de moverla) o, con
  /// `name == null`, vuelve a seguir el GPS.
  void setManualPickup(Coordinates position, {required String? name}) {
    _manualPickupName = name;
    _currentLocation = position;
    _notify();
  }

  /// Deja el punto elegido a mano y vuelve a la última posición del GPS
  /// (`null` = "Buscando ubicación" hasta que responda).
  void followGps() {
    _manualPickupName = null;
    _currentLocation = _gpsLocation;
    _notify();
  }

  Future<Result<void>> _refreshLocation({required bool force}) async {
    // Punto elegido a mano: el GPS no lo cambia.
    if (_manualPickupName != null) return const Result.ok(null);
    _locationChanged = false;
    final cached = force ? null : await _location.lastKnownPosition();
    if (cached != null) _gpsLocation ??= cached;
    // Pudo elegir un punto mientras se esperaba: ese manda.
    if (_disposed || _manualPickupName != null) {
      return const Result.ok(null);
    }
    if (cached != null && _currentLocation == null) {
      _currentLocation = cached;
      _notify();
    }

    // "Buscando ubicación…" solo si aún no hay ninguna: con una ya mostrada
    // se actualiza en silencio (si se movió más de [locationChangeMeters]).
    _locating = _currentLocation == null;
    if (_locating) _notify();
    final gps = await _location.currentPosition();
    _locating = false;
    if (_disposed) return const Result.ok(null);
    if (gps != null) _gpsLocation = gps;
    if (_manualPickupName != null) {
      _notify();
      return const Result.ok(null);
    }
    if (gps == null) {
      _notify();
      return const Result.ok(null);
    }

    final shown = cached ?? _currentLocation;
    final isNew =
        force || shown == null || shown.distanceTo(gps) > locationChangeMeters;

    if (isNew) {
      _currentLocation = gps;
      await _location.rememberPosition(gps);
      _locationChanged = true;
    } else {
      _currentLocation = shown;
    }
    _notify();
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
    if (_watchingSupport) _support.stopWatchingReplies();
    _nameSub?.cancel();
    _pendingSub?.cancel();
    _identitySub?.cancel();
    _requirementSub?.cancel();
    // Sin `dispose()` de los Command: si alguno sigue corriendo, su
    // `notifyListeners` final reventaría.
    for (final c in [
      load,
      refreshLocation,
      forceRefreshLocation,
      loadFavorites,
      removeFavorite,
    ]) {
      c.removeListener(notifyListeners);
    }
    super.dispose();
  }
}
