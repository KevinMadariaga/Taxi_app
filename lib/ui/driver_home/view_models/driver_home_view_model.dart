import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Algo que la pantalla atiende una sola vez (navegar, avisar).
sealed class DriverHomeEvent {
  const DriverHomeEvent();
}

/// Un viaje quedó asignado a este conductor: lo aceptó él o el cliente aceptó
/// su contraoferta.
class TripAssigned extends DriverHomeEvent {
  const TripAssigned(this.requestId);

  final String requestId;
}

/// La solicitud que tenía abierta dejó de estar disponible.
class RequestClosed extends DriverHomeEvent {
  const RequestClosed({required this.cancelledByClient});

  final bool cancelledByClient;
}

class MembershipActivated extends DriverHomeEvent {
  const MembershipActivated();
}

/// Inicio del conductor: perfil, conexión, solicitudes cercanas y la que
/// tiene abierta.
class DriverHomeViewModel extends ChangeNotifier {
  DriverHomeViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required TripRequestRepository trips,
    required DriverPresenceRepository presence,
    required LocationRepository location,
    required RouteRepository routes,
    required TripAlertsRepository alerts,
    required SessionRepository session,
    this.welcomeIfActive = false,
  }) : _auth = auth,
       _users = users,
       _trips = trips,
       _presence = presence,
       _location = location,
       _routes = routes,
       _alerts = alerts,
       _session = session {
    toggleConnection = Command0(_toggleConnection)..addListener(_notify);
    accept = Command0(_accept)..addListener(_notify);
    sendCounteroffer = Command1(_sendCounteroffer)..addListener(_notify);
    switchToClient = Command0(_switchToClient)..addListener(_notify);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final TripRequestRepository _trips;
  final DriverPresenceRepository _presence;
  final LocationRepository _location;
  final RouteRepository _routes;
  final TripAlertsRepository _alerts;
  final SessionRepository _session;

  /// Dar la bienvenida si la membresía ya está activa al abrir (llegó desde
  /// la notificación de activación).
  final bool welcomeIfActive;

  /// Fresco para el radio de 3 km del reparto, sin castigar la batería.
  static const Duration presenceInterval = Duration(minutes: 2);

  /// Por debajo de esto solo se da señal de vida, sin republicar la posición.
  static const double _republishMeters = 100;

  static const _offlineError = AppException(
    'No se pudo completar. Revisa tu conexión e intenta de nuevo.',
  );

  late final Command0<void> toggleConnection;

  /// Acepta la solicitud abierta.
  late final Command0<void> accept;

  /// Propone otro valor para la solicitud abierta.
  late final Command1<void, double> sendCounteroffer;
  late final Command0<void> switchToClient;

  final _events = StreamController<DriverHomeEvent>();

  /// Un solo oyente: la pantalla.
  Stream<DriverHomeEvent> get events => _events.stream;

  StreamSubscription<DriverProfile>? _profileSub;
  StreamSubscription<String?>? _assignedSub;
  StreamSubscription<List<OpenTripRequest>>? _requestsSub;
  StreamSubscription<RequestAvailability>? _availabilitySub;
  StreamSubscription<String>? _nameSub;
  Timer? _presenceTimer;
  Timer? _membershipTimer;
  bool _disposed = false;

  DriverProfile? _profile;
  String? _cachedName;
  ({double average, int count})? _tripRating;
  Coordinates? _position;
  Coordinates? _publishedPosition;
  bool _preparingLocation = false;
  bool? _wasActive;
  bool _expiring = false;

  List<OpenTripRequest> _allRequests = const [];
  List<OpenTripRequest> _requests = const [];
  bool _checkStaleAlerts = true;
  OpenTripRequest? _selected;
  List<Coordinates> _pickupRoute = const [];
  List<Coordinates> _tripRoute = const [];

  /// Descarta las rutas pedidas para una tarjeta que ya se cerró.
  int _routeRequest = 0;

  final _seen = <String>{};

  /// Las que ya pasaron por el listado; `null` hasta el primer envío, que
  /// trae las que estaban de antes y no son novedad.
  Set<String>? _listed;

  /// Las últimas en llegar, hasta que se abren o llega otra.
  Set<String> _new = const {};
  final _announcedTrips = <String>{};

  /// Direcciones ya resueltas, por punto: los snapshots son frecuentes y cada
  /// uno trae las solicitudes de nuevo sin ellas.
  final _addresses = <String, String>{};
  final _resolvingAddresses = <String>{};

  String? get userId => _auth.currentUserId;

  /// El nombre guardado en el teléfono solo se usa mientras llega el perfil:
  /// puede estar desactualizado.
  String get displayName => switch (_profile?.name) {
    final String name when name.isNotEmpty => name,
    _ => _cachedName ?? 'Conductor',
  };
  String? get photoUrl => _profile?.photoUrl;
  bool get isMoto => _profile?.isMoto ?? false;

  bool get _hasProfileRating => (_profile?.ratingCount ?? 0) > 0;
  double get rating =>
      _hasProfileRating ? _profile!.rating : _tripRating?.average ?? 0;
  int get ratingCount =>
      _hasProfileRating ? _profile!.ratingCount : _tripRating?.count ?? 0;

  /// Antes no se sabe si está conectado ni si tiene membresía.
  bool get isProfileLoaded => _profile != null;
  bool get isConnected => _profile?.isConnected ?? false;
  bool get hasMembership => _wasActive ?? false;

  Coordinates? get position => _position;

  /// Solicitudes cercanas, de la más próxima a la más lejana.
  List<OpenTripRequest> get requests => _requests;

  bool isNew(OpenTripRequest request) => _new.contains(request.id);

  /// La que el conductor tiene abierta.
  OpenTripRequest? get selected => _selected;

  /// Trazado del conductor a la recogida; vacío si no hay ruta por calle.
  List<Coordinates> get pickupRoute => _pickupRoute;

  /// Trazado de la recogida al destino.
  List<Coordinates> get tripRoute => _tripRoute;

  void start() {
    final uid = userId;
    if (uid == null || uid.isEmpty || _profileSub != null) return;
    _nameSub = _session.cachedNameChanges.listen(_useCachedName);
    unawaited(_session.cachedName().then(_useCachedName));
    _profileSub = _users
        .watchDriver(uid)
        .listen(_onProfile, onError: _report('perfil'));
    _assignedSub = _trips
        .watchAssigned(uid)
        .listen(
          (id) => id == null ? null : _announceTrip(id),
          onError: _report('viaje asignado'),
        );
  }

  void _useCachedName(String? name) {
    if (name == null || name.isEmpty) return;
    _cachedName = name;
    _notify();
  }

  void Function(Object, StackTrace) _report(String what) =>
      (e, st) => ErrorReporter.report(e, st, reason: 'driver_home: $what');

  // ── Perfil, conexión y membresía ────────────────────────────────────────

  void _onProfile(DriverProfile profile) {
    final wasConnected = isConnected;
    final vehicleChanged = _profile?.vehicleType != profile.vehicleType;
    _profile = profile;
    if (!_hasProfileRating && _tripRating == null) {
      unawaited(_loadRatingFromTrips());
    }

    if (isConnected && !wasConnected) {
      _startReceiving();
    } else if (!isConnected && wasConnected) {
      _stopReceiving();
    } else if (vehicleChanged) {
      _refreshRequests();
    }
    _checkMembership();
    _notify();
  }

  Future<void> _loadRatingFromTrips() async {
    _tripRating = (average: 0, count: 0);
    final result = await _trips.driverRatingFromTrips(_profile!.id);
    if (result case Ok(:final value)) _tripRating = value;
    _notify();
  }

  void _checkMembership() {
    final profile = _profile!;
    final now = DateTime.now();
    final active = profile.hasMembershipAt(now);
    final expires = profile.membershipExpiresAt;

    // Firestore no avisa por el solo paso del tiempo.
    _membershipTimer?.cancel();
    if (active && expires != null) {
      _membershipTimer = Timer(expires.difference(now), () {
        _checkMembership();
        _notify();
      });
    }
    if (profile.membershipActive && !active) unawaited(_expireMembership());

    final before = _wasActive;
    _wasActive = active;
    if (!active) {
      // Venció conectado: si no, el botón seguiría en "Conectado" sin poder
      // recibir viajes.
      if (before == true && isConnected) {
        unawaited(_users.setDriverAvailable(profile.id, false));
      }
    } else if (before == false || (before == null && welcomeIfActive)) {
      if (before == false) unawaited(_alerts.membershipActivated(profile.id));
      _events.add(const MembershipActivated());
    }
  }

  Future<void> _expireMembership() async {
    if (_expiring) return;
    _expiring = true;
    await _users.expireMembership(_profile!.id);
    _expiring = false;
  }

  Future<Result<void>> _toggleConnection() async {
    final uid = userId;
    if (uid == null) return const Result.error(_offlineError);
    return _readable(await _users.setDriverAvailable(uid, !isConnected));
  }

  /// El texto crudo de una excepción de Firebase no llega a la pantalla.
  static Result<void> _readable(Result<void> result) => switch (result) {
    Error(:final error) when error is! AppException => const Result.error(
      _offlineError,
    ),
    _ => result,
  };

  Future<Result<void>> _switchToClient() async {
    final uid = userId;
    // Sin esto, el cambio de perfil reabriría la bienvenida al salir.
    await _profileSub?.cancel();
    _membershipTimer?.cancel();
    if (uid == null) return const Result.ok(null);
    final result = await _users.switchToClient(uid);
    if (result is Ok) await _session.remember(role: UserRole.client);
    return result;
  }

  // ── Posición ────────────────────────────────────────────────────────────

  Future<bool> isGpsOn() => _location.isServiceEnabled();
  Future<void> openGpsSettings() => _location.openSettings();
  Future<bool> hasLocationPermission() => _location.hasPermission();
  Future<bool> requestLocationPermission() => _location.requestPermission();
  Future<bool> hasBackgroundPermission() => _location.hasBackgroundPermission();
  Future<void> openAppSettings() => _location.openAppSettings();

  /// Pide el permiso "siempre" y, si lo dan, que el ahorro de batería no
  /// corte el rastreo durante el viaje.
  Future<bool> requestBackgroundPermission() async {
    if (!await _location.requestBackgroundPermission()) return false;
    unawaited(_location.requestUnrestrictedBattery());
    return true;
  }

  /// Primera posición al entrar. Mientras tanto no se publica otra en
  /// paralelo al conectarse (ver [_startReceiving]).
  Future<void> prepareLocation() async {
    _preparingLocation = true;
    await refreshPosition();
    _preparingLocation = false;
  }

  /// Lee el GPS y, si está conectado, publica la posición.
  Future<void> refreshPosition() async {
    final position = await _location.currentDriverPosition();
    if (_disposed || position == null) return;
    _position = position;
    _publishPosition(position);
    _refreshRequests();
    _notify();
  }

  /// Desconectado no se publica nunca: el cliente lo vería disponible. Sin
  /// `await`: sin red la escritura espera a que vuelva la conexión.
  void _publishPosition(Coordinates position) {
    final uid = userId;
    if (uid == null || !isConnected || _announcedTrips.isNotEmpty) return;
    final last = _publishedPosition;
    final moved = last == null || last.distanceTo(position) >= _republishMeters;
    if (moved) _publishedPosition = position;
    unawaited(
      _presence.publish(
        uid,
        vehicleType: _profile?.vehicleType,
        // Quieto, solo señal de vida: el cliente filtra por frescura y el más
        // disponible de todos se caía del mapa por no moverse.
        position: moved ? position : null,
      ),
    );
  }

  // ── Solicitudes ─────────────────────────────────────────────────────────

  void _startReceiving() {
    _presenceTimer = Timer.periodic(
      presenceInterval,
      (_) => unawaited(refreshPosition()),
    );
    final position = _position;
    // Con `prepareLocation` en curso ya se publica al terminar.
    if (position != null) {
      _publishPosition(position);
    } else if (!_preparingLocation) {
      unawaited(refreshPosition());
    }

    _checkStaleAlerts = true;
    _requestsSub = _trips.watchOpen(_profile!.id).listen((all) {
      _allRequests = all;
      _refreshRequests(fromServer: true);
      _notify();
    }, onError: _report('solicitudes'));
  }

  void _stopReceiving() {
    _presenceTimer?.cancel();
    _publishedPosition = null;
    unawaited(_requestsSub?.cancel());
    _requestsSub = null;
    _allRequests = const [];
    _requests = const [];
    _listed = null;
    _new = const {};
    closeRequest();
  }

  void _refreshRequests({bool fromServer = false}) {
    Set<String> clients() => {for (final r in _requests) r.clientId};
    final before = clients();
    _requests = [
      for (final r in nearbyRequests(
        _allRequests,
        driver: _position,
        vehicleType: _profile?.vehicleType,
      ))
        _withAddress(r),
    ];
    final current = clients();
    _markNew(fromServer: fromServer);

    // El aviso "Solicitud entrante" se identifica por cliente: solo se
    // retira si no le queda ninguna otra solicitud en la lista.
    final gone = before.difference(current);
    if (gone.isNotEmpty) unawaited(_alerts.dismissIncomingRequests(gone));
    if (fromServer && _checkStaleAlerts) {
      _checkStaleAlerts = false;
      unawaited(_alerts.dismissStaleIncomingRequests(current));
    }

    final selected = _selected;
    if (selected != null) {
      _selected = _requests.firstWhere(
        (r) => r.id == selected.id,
        orElse: () => selected.measuredFrom(_position),
      );
    }
  }

  void _markNew({required bool fromServer}) {
    final listed = _listed;
    if (listed == null && !fromServer) return;
    final ids = {for (final r in _requests) r.id};
    final arrived = listed == null ? const <String>{} : ids.difference(listed);
    if (arrived.isNotEmpty) _new = arrived;
    _listed = {...?listed, ...ids};
  }

  static String _pointKey(Coordinates p) =>
      '${p.latitude.toStringAsFixed(5)},${p.longitude.toStringAsFixed(5)}';

  OpenTripRequest _withAddress(OpenTripRequest request) {
    if (request.pickupAddress != null) return request;
    final address = _addresses[_pointKey(request.pickup)];
    if (address != null) return request.copyWith(pickupAddress: address);
    unawaited(_resolveAddress(request.pickup));
    return request;
  }

  Future<void> _resolveAddress(Coordinates point) async {
    final key = _pointKey(point);
    if (!_resolvingAddresses.add(key)) return;
    final address = await _location.addressFor(point);
    _resolvingAddresses.remove(key);
    // El texto genérico es "sin resultado": se reintenta con el próximo
    // cambio de la lista.
    if (_disposed || address == textoSinDireccion) return;
    _addresses[key] = address;
    _refreshRequests();
    _notify();
  }

  void openRequest(OpenTripRequest request) {
    final uid = userId;
    if (uid == null) return;
    closeRequest();
    _selected = request.measuredFrom(_position);
    _new = _new.difference({request.id});
    if (_seen.add(request.id)) unawaited(_trips.markSeen(request.id));
    _availabilitySub = _trips
        .watchAvailability(request.id, uid)
        .listen((value) => _onAvailability(request.id, value));
    unawaited(_traceRoutes(request));
    _notify();
  }

  void _onAvailability(String requestId, RequestAvailability value) {
    switch (value) {
      case RequestAvailability.open:
        return;
      case RequestAvailability.assignedToMe:
        _announceTrip(requestId);
      case RequestAvailability.cancelledByClient:
      case RequestAvailability.unavailable:
        // Si está aceptando, el resultado de aceptar ya lo explica.
        if (!accept.running) {
          _events.add(
            RequestClosed(
              cancelledByClient: value == RequestAvailability.cancelledByClient,
            ),
          );
        }
        closeRequest();
    }
  }

  void closeRequest() {
    unawaited(_availabilitySub?.cancel());
    _availabilitySub = null;
    _selected = null;
    _routeRequest++;
    _pickupRoute = const [];
    _tripRoute = const [];
    _notify();
  }

  Future<void> _traceRoutes(OpenTripRequest request) async {
    final current = ++_routeRequest;
    // La posición puede ser vieja tras horas conectado: se refresca antes de
    // trazar.
    await refreshPosition();
    if (_disposed || current != _routeRequest) return;
    final from = _position;
    final destination = request.destination;

    Future<List<Coordinates>> trace(Coordinates? a, Coordinates? b) async {
      if (a == null || b == null) return const [];
      return switch (await _routes.traceRoad(a, b)) {
        Ok(:final value) => value,
        Error() => const [],
      };
    }

    final (pickup, trip) = await (
      trace(from, request.pickup),
      trace(request.pickup, destination),
    ).wait;
    if (_disposed || current != _routeRequest) return;
    _pickupRoute = pickup;
    _tripRoute = trip;
    _notify();
  }

  /// El conductor tal como queda copiado en la solicitud.
  DriverProfile? get _signature => _profile?.copyWith(
    name: displayName,
    rating: rating,
    ratingCount: ratingCount,
  );

  /// Posición fresca para guardar en la solicitud: con ella se calcula la
  /// primera ruta de recogida.
  Future<Coordinates?> _freshPosition() async {
    final fresh = await _location.currentDriverPosition();
    if (fresh != null) _position = fresh;
    return _position;
  }

  Future<Result<void>> _accept() async {
    final request = _selected;
    if (request == null) {
      return const Result.error(RequestUnavailableException());
    }
    final position = await _freshPosition();
    final driver = _signature;
    if (driver == null) return const Result.error(_offlineError);
    final result = await _trips.acceptAsDriver(
      request.id,
      driver: driver,
      position: position,
    );
    if (result is Ok) _announceTrip(request.id);
    return _readable(result);
  }

  Future<Result<void>> _sendCounteroffer(double fare) async {
    final request = _selected;
    if (request == null) {
      return const Result.error(RequestUnavailableException());
    }
    final position = await _freshPosition();
    final driver = _signature;
    if (driver == null) return const Result.error(_offlineError);
    final result = await _trips.sendCounteroffer(
      request.id,
      fare: fare,
      driver: driver,
      position: position,
    );
    // Se refleja ya, sin esperar a que vuelva de Firestore.
    if (result is Ok && _selected?.id == request.id) {
      _selected = _selected!.copyWith(myOffer: fare);
    }
    return _readable(result);
  }

  void _announceTrip(String requestId) {
    // Llega por hasta tres caminos (aceptar, la tarjeta abierta y los viajes
    // asignados): se navega una sola vez.
    if (_disposed || !_announcedTrips.add(requestId)) return;
    _presenceTimer?.cancel();
    _events.add(TripAssigned(requestId));
  }

  /// Valores sugeridos al contraofertar, de menor a mayor.
  static List<int> counterofferOptions(double? clientFare) {
    final fare = (clientFare ?? 0).round();
    final base = fare > 0 ? fare : 10000;
    return [
      for (final extra in const [1000, 2000, 3000, 5000, 7000]) base + extra,
    ];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _presenceTimer?.cancel();
    _membershipTimer?.cancel();
    unawaited(_nameSub?.cancel());
    unawaited(_profileSub?.cancel());
    unawaited(_assignedSub?.cancel());
    unawaited(_requestsSub?.cancel());
    unawaited(_availabilitySub?.cancel());
    unawaited(_events.close());
    for (final command in [
      toggleConnection,
      accept,
      sendCounteroffer,
      switchToClient,
    ]) {
      command.removeListener(_notify);
    }
    super.dispose();
  }
}
