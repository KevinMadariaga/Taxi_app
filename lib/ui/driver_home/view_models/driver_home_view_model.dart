import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/support_chat/support_chat_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/data/repositories/wallet/wallet_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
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

/// Completó su primera carrera sin comisión y aún no recarga: para aceptar
/// más, recarga saldo (spec 001 RF-59).
class FirstTripCompleted extends DriverHomeEvent {
  const FirstTripCompleted();
}

/// Uno de los dos trazados de una solicitud: al cliente o al destino.
typedef _RoadKey = ({String id, bool toClient});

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
    required PenaltyRepository penalties,
    required TripRepository finishedTrips,
    required SupportChatRepository support,
    required DriverStatusRepository status,
    required WalletRepository wallet,
  }) : _auth = auth,
       _users = users,
       _trips = trips,
       _presence = presence,
       _location = location,
       _routes = routes,
       _alerts = alerts,
       _session = session,
       _penalties = penalties,
       _finishedTrips = finishedTrips,
       _support = support,
       _driverStatus = status,
       _wallet = wallet {
    toggleConnection = Command0(_toggleConnection)..addListener(_notify);
    accept = Command0(_accept)..addListener(_notify);
    sendCounteroffer = Command1(_sendCounteroffer)..addListener(_notify);
  }

  final AuthRepository _auth;
  final UserRepository _users;
  final TripRequestRepository _trips;
  final DriverPresenceRepository _presence;
  final LocationRepository _location;
  final RouteRepository _routes;
  final TripAlertsRepository _alerts;
  final SessionRepository _session;
  final PenaltyRepository _penalties;
  final TripRepository _finishedTrips;
  final SupportChatRepository _support;
  final DriverStatusRepository _driverStatus;
  final WalletRepository _wallet;

  /// Fresco para el radio de 4 km del reparto, sin castigar la batería.
  static const Duration presenceInterval = Duration(minutes: 2);

  /// Con una solicitud abierta cerca hay un cliente mirando el mapa: se envía
  /// seguido para que lo vea moverse. Sin nadie mirando no vale el gasto.
  static const Duration liveInterval = Duration(seconds: 10);
  static const double _liveMeters = 25;

  /// Tope de la espera inicial: con el GPS o la red lentos se muestra lo que
  /// haya.
  static const Duration entryTimeout = Duration(seconds: 6);

  /// Por debajo de esto solo se da señal de vida, sin republicar la posición.
  static const double _republishMeters = 100;

  /// Si el conductor se movió menos de esto, la ruta al cliente sigue valiendo.
  static const double _retraceMeters = 100;

  static const _offlineError = AppException(
    'No se pudo completar. Revisa tu conexión e intenta de nuevo.',
  );

  late final Command0<void> toggleConnection;

  /// Acepta la solicitud abierta.
  late final Command0<void> accept;

  /// Propone otro valor para la solicitud abierta.
  late final Command1<void, double> sendCounteroffer;

  final _events = StreamController<DriverHomeEvent>();

  /// Un solo oyente: la pantalla.
  Stream<DriverHomeEvent> get events => _events.stream;

  StreamSubscription<DriverProfile>? _profileSub;
  StreamSubscription<String?>? _assignedSub;
  StreamSubscription<List<OpenTripRequest>>? _requestsSub;
  StreamSubscription<RequestAvailability>? _availabilitySub;
  StreamSubscription<String>? _nameSub;
  StreamSubscription<bool>? _penaltySub;
  StreamSubscription<DriverStatus>? _statusSub;
  StreamSubscription<CommissionProgram>? _programSub;
  bool _owesPenalty = false;
  Timer? _presenceTimer;
  Timer? _liveTimer;
  Timer? _phaseTimer;
  Timer? _entryTimer;
  final _ready = Completer<void>();
  bool _locationSettled = false;
  bool _requestsSettled = false;
  bool _entryExpired = false;
  bool _profileFailed = false;
  bool _disposed = false;

  /// Con la actualización obligatoria encima ya no puede atender viajes.
  bool _suspended = false;

  DriverProfile? _profile;

  /// `conductores_estado/{uid}` y `config/comision` (spec 001). Hasta que
  /// llega el programa no se sabe si rige la comisión.
  DriverStatus _status = DriverStatus.empty;
  bool _statusLoaded = false;
  CommissionProgram _program = CommissionProgram.none;
  bool _programLoaded = false;
  bool _firstTripChecked = false;
  String? _cachedName;
  ({double average, int count})? _tripRating;
  Coordinates? _position;
  Coordinates? _publishedPosition;
  bool _preparingLocation = false;
  bool _inBackground = false;

  /// Recién abierta o de vuelta, y aún no se publica dónde está. Es lo único
  /// que se termina de enviar si la minimizan enseguida: sin eso, ni le
  /// llegarían los avisos de esta zona ni lo vería el cliente.
  bool _owesPosition = true;
  bool _readingLive = false;

  List<OpenTripRequest> _allRequests = const [];
  List<OpenTripRequest> _requests = const [];
  bool _checkStaleAlerts = true;
  OpenTripRequest? _selected;
  List<Coordinates> _pickupRoute = const [];
  List<Coordinates> _tripRoute = const [];

  /// Trazados ya pedidos, hasta que su solicitud sale de la lista.
  final _roads =
      <_RoadKey, ({Coordinates from, Future<List<Coordinates>> points})>{};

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

  /// En el siguiente viaje cobra menos por haber cancelado uno en curso.
  bool get owesPenalty => _owesPenalty;

  bool get _hasProfileRating => (_profile?.ratingCount ?? 0) > 0;
  double get rating =>
      _hasProfileRating ? _profile!.rating : _tripRating?.average ?? 0;
  int get ratingCount =>
      _hasProfileRating ? _profile!.ratingCount : _tripRating?.count ?? 0;

  /// Ya se sabe todo lo que muestra el inicio: si está conectado, dónde está
  /// y qué solicitudes tiene cerca. No vuelve a `false`.
  bool get isReady => _ready.isCompleted;
  Future<void> get ready => _ready.future;

  /// Antes no se sabe si está conectado.
  bool get isProfileLoaded => _profile != null;

  /// No llegó el perfil (sin red ni caché, o sin permiso): sin él la entrada
  /// esperaría para siempre.
  bool get profileFailed => _profileFailed;

  void retryProfile() {
    final uid = userId;
    if (uid == null) return;
    _profileFailed = false;
    unawaited(_profileSub?.cancel());
    _profileSub = _watchProfile(uid);
    _notify();
  }

  StreamSubscription<DriverProfile> _watchProfile(String uid) => _users
      .watchDriver(uid)
      .listen(
        _onProfile,
        onError: (Object e, StackTrace st) {
          _profileFailed = true;
          _notify();
          _report('perfil')(e, st);
        },
      );

  bool _paymentsHint = false;

  /// "Configura tus medios de pago": se va al cerrarlo o al registrarlos.
  bool get showPaymentsHint =>
      _paymentsHint && !(_profile?.hasPaymentAccounts ?? true);

  /// Una sola vez por conductor en este teléfono, si no ha registrado a dónde
  /// le transfieren.
  Future<void> maybeShowPaymentsHint() async {
    final uid = userId;
    if (uid == null || _profile == null || _profile!.hasPaymentAccounts) {
      return;
    }
    _paymentsHint = await _session.takePaymentsHint(uid);
    _notify();
  }

  void dismissPaymentsHint() {
    _paymentsHint = false;
    _notify();
  }

  /// Perfil completo para editarlo; `null` sin red.
  Future<AccountProfile?> loadAccount() async {
    final uid = userId;
    if (uid == null) return null;
    return switch (await _users.getAccount(uid)) {
      Ok(:final value) => value,
      Error() => null,
    };
  }

  bool get isConnected => _profile?.isConnected ?? false;

  /// Rige la comisión para este conductor (entrada en vigor o grupo de
  /// prueba). Antes es la fase previa (002 RF-46).
  bool get commissionMode => _program.activeFor(_status, DateTime.now());

  /// Aviso fijo del inicio (RF-22): sin saldo no podrá aceptar.
  bool get showLowBalance =>
      commissionMode && _statusLoaded && _status.lowBalance;

  /// Alerta "Validar identidad" (002 RF-6, RF-46), en las dos fases,
  /// mientras no esté validado; `null` si no hay que mostrarla o aún no se
  /// sabe. Con ella no puede aceptar ni contraofertar (RF-48).
  IdentityState? get identityAlert =>
      _statusLoaded && _status.identity != IdentityState.verified
      ? _status.identity
      : null;

  /// Aviso del registro de conductor (004 RF-25): por enviar, en revisión o
  /// por corregir; `null` con la aprobación, sin validar ni registro (lo dice
  /// la alerta de identidad) o sin saberlo aún.
  RegistrationState? get registrationAlert {
    if (!_statusLoaded) return null;
    return switch (_status.registrationState) {
      final s &&
          (RegistrationState.unconfirmed ||
              RegistrationState.pending ||
              RegistrationState.rejected) =>
        s,
      _ => null,
    };
  }

  /// Motivo del rechazo del registro.
  String? get registrationRejection => _status.registration?.rejection?.reason;

  /// `config/comision.exigirTarjeta` (004 RF-38).
  bool get requiresCard => _program.requiresCard;

  /// `carro` o `moto`: el vehículo en uso.
  String get vehicleType => isMoto ? 'moto' : 'carro';

  /// Sin foto o modelo, antes de la tarjeta hay que completar el vehículo.
  bool get isVehicleComplete => _profile?.isVehicleComplete ?? false;

  /// Tarjeta del vehículo en uso de un conductor aprobado que no la tiene
  /// aprobada con la placa del perfil (004 RF-41): la que está en revisión o
  /// por corregir, o una sin enviar (`CardState.none`). `null` si la tiene o
  /// aún no se sabe.
  VehicleCard? get cardAlert {
    if (!_statusLoaded || _profile == null) return null;
    if (!_status.isActivated || _status.cardInUse) return null;
    final card = _status.cards[vehicleType];
    return switch (card?.state) {
      CardState.inReview || CardState.rejected => card,
      _ => VehicleCard(type: vehicleType),
    };
  }

  /// Su primera carrera no paga comisión (RF-58): se le dice antes de
  /// aceptar o contraofertar.
  bool get firstTripNotice =>
      commissionMode && _statusLoaded && _status.firstTripPending;

  /// Conectado y habilitado: solo así se publica la posición y se reciben
  /// solicitudes. Con la comisión, el nivel "puede recibir" (el saldo no
  /// cuenta, RF-16); en la fase previa, sin deshabilitar ni en pausa, sin
  /// mirar la identidad (002 RF-46). Hasta que llega el programa no se sabe
  /// cuál rige; sin el estado (sin red ni caché) la fase previa recibe igual:
  /// el reparto del servidor ya deja fuera al deshabilitado.
  bool get _online => _onlineAt(DateTime.now());

  bool _onlineAt(DateTime now) {
    if (_suspended || !isConnected || !_programLoaded) return false;
    if (_program.activeFor(_status, now)) {
      return _status.canReceive(now, requiresCard: _program.requiresCard);
    }
    final pause = _status.pausedUntil;
    return !_status.disabled && (pause == null || !pause.isAfter(now));
  }

  Coordinates? get position => _position;

  /// Solicitudes cercanas: las nuevas y luego las demás, cada grupo de la más
  /// próxima a la más lejana.
  List<OpenTripRequest> get requests => _new.isEmpty
      ? _requests
      : [..._requests.where(isNew), ..._requests.where((r) => !isNew(r))];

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
    _support.watchReplies(uid);
    _entryTimer = Timer(entryTimeout, () {
      _entryExpired = true;
      _notify();
    });
    _nameSub = _session.cachedNameChanges.listen(_useCachedName);
    unawaited(_session.cachedName().then(_useCachedName));
    _penaltySub = _penalties.watchPending(uid, asDriver: true).listen((
      pending,
    ) {
      _owesPenalty = pending;
      _notify();
    });
    _programSub = _driverStatus.watchProgram().listen(
      _onProgram,
      onError: (Object e, StackTrace st) {
        _report('programa de comisión')(e, st);
        _onProgram(_program);
      },
    );
    _statusSub = _driverStatus
        .watch(uid)
        .listen(_onStatus, onError: _report('estado del conductor'));
    _profileSub = _watchProfile(uid);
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

  // ── Perfil y conexión ───────────────────────────────────────────────────

  void _onProfile(DriverProfile profile) {
    // En línea = conectado y habilitado: habilitarse estando "Conectado"
    // también debe empezar a recibir.
    final wasOnline = _online;
    final vehicleChanged = _profile?.vehicleType != profile.vehicleType;
    _profile = profile;
    _profileFailed = false;
    if (!_hasProfileRating && _tripRating == null) {
      unawaited(_loadRatingFromTrips());
    }
    _applyOnline(wasOnline, vehicleChanged: vehicleChanged);
  }

  void _onProgram(CommissionProgram program) {
    final wasOnline = _online;
    _program = program;
    _programLoaded = true;
    _onPhaseInputs(wasOnline);
  }

  void _onStatus(DriverStatus status) {
    final wasOnline = _online;
    _status = status;
    _statusLoaded = true;
    _onPhaseInputs(wasOnline);
  }

  void _onPhaseInputs(bool wasOnline) {
    _scheduleNextChange();
    _checkFirstTripDone();
    _applyOnline(wasOnline);
  }

  /// Firestore no avisa por el solo paso del tiempo: al llegar la entrada en
  /// vigor o la fecha del grupo de prueba, cambia de fase sin reiniciar
  /// (001 CA-55). Si el reloj se adelanta, se vuelve a programar.
  void _scheduleNextChange() {
    _phaseTimer?.cancel();
    final now = DateTime.now();
    final next = _program.nextChange(_status, now);
    if (next == null) return;
    _phaseTimer = Timer(next.difference(now), () {
      if (_disposed) return;
      final wasOnline = _onlineAt(
        next.subtract(const Duration(microseconds: 1)),
      );
      _onPhaseInputs(wasOnline);
    });
  }

  void _applyOnline(bool wasOnline, {bool vehicleChanged = false}) {
    if (_profile == null) return _notify();
    if (_online && !wasOnline) {
      _startReceiving();
    } else if (!_online && wasOnline) {
      _stopReceiving();
    } else if (vehicleChanged) {
      _refreshRequests();
    }
    _notify();
  }

  /// RF-59: completó la primera y su único movimiento es esa carrera (no ha
  /// recargado). Una vez por pantalla; sale cada vez que abre el inicio
  /// hasta que recarga.
  void _checkFirstTripDone() {
    final uid = userId;
    if (_firstTripChecked ||
        uid == null ||
        !_statusLoaded ||
        !commissionMode ||
        !_status.lowBalance) {
      return;
    }
    _firstTripChecked = true;
    unawaited(
      _wallet.watchMovements(uid, limit: 2).first.then((movements) {
        if (_disposed || movements.isEmpty) return;
        if (movements.every((m) => m.type == WalletMovementType.firstTrip)) {
          _events.add(const FirstTripCompleted());
        }
      }, onError: _report('movimientos')),
    );
  }

  Future<void> _loadRatingFromTrips() async {
    _tripRating = (average: 0, count: 0);
    final result = await _trips.driverRatingFromTrips(_profile!.id);
    if (result case Ok(:final value)) _tripRating = value;
    _notify();
  }

  /// La actualización obligatoria tapó la app (001 RF-74): se desconecta
  /// como con "Desconectar" y, aunque el perfil siga "Conectado", no vuelve
  /// a publicar ni a recibir solicitudes en esta sesión.
  void suspendForUpdate() {
    if (_suspended) return;
    final wasOnline = _online;
    final wasConnected = isConnected;
    _suspended = true;
    _applyOnline(wasOnline);
    final uid = userId;
    if (wasConnected && uid != null) {
      unawaited(_users.setDriverAvailable(uid, false));
    }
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

  // ── Posición ────────────────────────────────────────────────────────────

  Future<bool> isGpsOn() => _location.isServiceEnabled();
  Future<void> openGpsSettings() => _location.openSettings();
  Future<bool> hasLocationPermission() => _location.hasPermission();
  Future<bool> requestLocationPermission() => _location.requestPermission();

  /// Su último viaje, si lo terminó sin calificar al cliente.
  Future<String?> unratedTripId() async {
    final uid = userId;
    if (uid == null) return null;
    return switch (await _finishedTrips.findUnrated(uid, asDriver: true)) {
      Ok(:final value) => value,
      Error() => null,
    };
  }

  Future<bool> hasBackgroundPermission() => _location.hasBackgroundPermission();

  /// Toca explicar la ubicación en segundo plano al conectarse: una sola vez.
  Future<bool> takeBackgroundNotice() async {
    final uid = userId;
    return uid != null && await _session.takeBackgroundNotice(uid);
  }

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
    skipLocation();
  }

  /// No hay (más) posición que esperar: sin GPS o sin permiso el inicio se
  /// muestra igual.
  void skipLocation() {
    _locationSettled = true;
    _notify();
  }

  /// Con la app minimizada no se lee el GPS ni se publica nada. Los avisos de
  /// solicitudes nuevas siguen llegando: el servidor reparte con la última
  /// posición guardada.
  void enterBackground() {
    _inBackground = true;
    _updateLive();
  }

  void enterForeground() {
    _inBackground = false;
    _owesPosition = true;
    _updateLive();
  }

  /// Lee el GPS y, si está conectado, publica la posición.
  Future<void> refreshPosition() async {
    if (_inBackground) return;
    if (_owesPosition) {
      // El GPS tarda unos segundos y pueden salirse antes.
      _usePosition(await _location.recentDriverPosition());
    }
    _usePosition(await _location.currentDriverPosition());
  }

  void _usePosition(Coordinates? position, {bool live = false}) {
    if (_disposed || position == null) return;
    _position = position;
    _publishPosition(position, live: live);
    _refreshRequests();
    _notify();
  }

  /// Hay una solicitud abierta donde el cliente alcanza a ver al conductor,
  /// sea o no de su tipo de vehículo: en el mapa salen los dos.
  bool get _isWatched {
    final position = _position;
    return position != null &&
        _allRequests.any(
          (r) => r.pickup.distanceTo(position) <= ConnectedDriver.visibleMeters,
        );
  }

  void _updateLive() {
    final live =
        !_disposed &&
        !_inBackground &&
        _online &&
        _announcedTrips.isEmpty &&
        _isWatched;
    if (!live) {
      _liveTimer?.cancel();
      _liveTimer = null;
      return;
    }
    _liveTimer ??= Timer.periodic(liveInterval, (_) => unawaited(_readLive()));
  }

  Future<void> _readLive() async {
    // Bajo techo el GPS tarda más que el intervalo.
    if (_readingLive) return;
    _readingLive = true;
    _usePosition(await _location.currentDriverPosition(), live: true);
    _readingLive = false;
  }

  /// Desconectado o en un viaje, el cliente no debe verlo disponible.
  void _leaveMap() {
    _presenceTimer?.cancel();
    _liveTimer?.cancel();
    _liveTimer = null;
    _publishedPosition = null;
    final uid = userId;
    if (uid != null) unawaited(_presence.remove(uid));
  }

  /// Desconectado no se publica nunca: el cliente lo vería disponible. Sin
  /// `await`: sin red la escritura espera a que vuelva la conexión.
  ///
  /// [live]: quieto no escribe nada; de la señal de vida se encarga el otro
  /// reloj.
  void _publishPosition(Coordinates position, {bool live = false}) {
    final uid = userId;
    if (uid == null || !_online) return;
    if (_inBackground && !_owesPosition) return;
    if (_announcedTrips.isNotEmpty) return;
    final last = _publishedPosition;
    final minimum = live ? _liveMeters : _republishMeters;
    final moved = last == null || last.distanceTo(position) >= minimum;
    if (live && !moved) return;
    if (moved) _publishedPosition = position;
    _owesPosition = false;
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
    _requestsSub = _trips
        .watchOpen(_profile!.id)
        .listen(
          (all) {
            _allRequests = all;
            _requestsSettled = true;
            _refreshRequests(fromServer: true);
            _notify();
          },
          onError: (Object e, StackTrace st) {
            _report('solicitudes')(e, st);
            _requestsSettled = true;
            _notify();
          },
        );
  }

  void _stopReceiving() {
    _leaveMap();
    unawaited(_requestsSub?.cancel());
    _requestsSub = null;
    _allRequests = const [];
    _requests = const [];
    _listed = null;
    _new = const {};
    _roads.clear();
    closeRequest();
  }

  void _refreshRequests({bool fromServer = false}) {
    _updateLive();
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

    final open = {for (final r in _allRequests) r.id, ?_selected?.id};
    _roads.removeWhere((key, _) => !open.contains(key.id));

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
        _dropRequest(requestId);
    }
  }

  /// Se perdió: se cierra y sale de la lista ya, sin esperar al servidor, para
  /// que no se pueda volver a tocar.
  void _dropRequest(String id) {
    if (_selected?.id == id) closeRequest();
    _allRequests = [
      for (final r in _allRequests)
        if (r.id != id) r,
    ];
    _refreshRequests();
    _notify();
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
    bool isCurrent() => !_disposed && current == _routeRequest;
    final toClient = (id: request.id, toClient: true);
    final destination = request.destination;

    if (destination != null) {
      final trip = (id: request.id, toClient: false);
      unawaited(
        _road(trip, request.pickup, destination).then((points) {
          if (!isCurrent()) return;
          _tripRoute = points;
          _notify();
        }),
      );
    }

    void showPickup(List<Coordinates> points) {
      // Si la nueva no salió por calle, mejor la que ya se veía.
      if (!isCurrent()) return;
      if (_pickupRoute.isNotEmpty && !_isRoad(points)) return;
      _pickupRoute = points;
      _notify();
    }

    // La de la vez anterior, mientras el GPS confirma que sigue sirviendo.
    final known = _roads[toClient]?.points;
    if (known != null) {
      unawaited(
        known.then((points) {
          if (_pickupRoute.isEmpty) showPickup(points);
        }),
      );
    }
    // La posición puede ser vieja tras horas conectado: se refresca antes de
    // trazar.
    await refreshPosition();
    final from = _position;
    if (!isCurrent() || from == null) return;
    showPickup(await _road(toClient, from, request.pickup));
  }

  /// Sin servicio de rutas llega una recta de dos puntos, o nada.
  static bool _isRoad(List<Coordinates> points) => points.length > 2;

  /// Cada trazado se le paga a Google: se reutiliza al volver a abrir la
  /// solicitud, también si todavía venía en camino.
  Future<List<Coordinates>> _road(
    _RoadKey key,
    Coordinates from,
    Coordinates to,
  ) {
    final known = _roads[key];
    if (known != null && known.from.distanceTo(from) < _retraceMeters) {
      return known.points;
    }
    final points = _routes
        .traceRoad(from, to)
        .then(
          (result) => switch (result) {
            Ok(:final value) => value,
            Error() => const <Coordinates>[],
          },
        );
    _roads[key] = (from: from, points: points);
    return points.then((value) {
      // Para volver a intentarlo la próxima vez.
      if (!_isRoad(value) && identical(_roads[key]?.points, points)) {
        _roads.remove(key);
      }
      return value;
    });
  }

  /// Posición fresca para guardar en la solicitud: con ella se calcula la
  /// primera ruta de recogida.
  Future<Coordinates?> _freshPosition() async {
    final fresh = await _location.currentDriverPosition();
    if (fresh != null) _position = fresh;
    return _position;
  }

  /// Sin la identidad validada, o con la tarjeta exigida y sin ella (004
  /// RF-19), no se pregunta al servidor (002 RF-48); sin estado conocido,
  /// sí: el servidor decide.
  Result<void>? get _identityBlock => switch (identityAlert) {
    final IdentityState state => Result.error(IdentityRequiredException(state)),
    null when requiresCard && cardAlert != null => const Result.error(
      CardRequiredException(),
    ),
    null => null,
  };

  Future<Result<void>> _accept() async {
    final request = _selected;
    if (request == null) {
      return const Result.error(RequestUnavailableException());
    }
    if (_identityBlock case final blocked?) return blocked;
    final position = await _freshPosition();
    if (_profile == null) return const Result.error(_offlineError);
    // Si el cliente cambió el valor, el servidor no la asigna y la tarjeta
    // muestra el nuevo al llegar de Firestore (RF-55).
    final result = await _trips.acceptAsDriver(
      request.id,
      seenFare: request.fare,
      position: position,
    );
    switch (result) {
      case Ok():
        _announceTrip(request.id);
      case Error(error: RequestUnavailableException()):
        if (!_disposed) _dropRequest(request.id);
      case Error():
    }
    return _readable(result);
  }

  Future<Result<void>> _sendCounteroffer(double fare) async {
    final request = _selected;
    if (request == null) {
      return const Result.error(RequestUnavailableException());
    }
    if (_identityBlock case final blocked?) return blocked;
    final position = await _freshPosition();
    if (_profile == null) return const Result.error(_offlineError);
    final result = await _trips.sendCounteroffer(
      request.id,
      fare: fare,
      position: position,
    );
    // Si ya no es la abierta, el aviso de que se perdió ya salió.
    if (!_disposed && _selected?.id == request.id) {
      switch (result) {
        case Ok():
          // Se refleja ya, sin esperar a que vuelva de Firestore.
          _selected = _selected!.copyWith(myOffer: fare);
        case Error(error: RequestUnavailableException()):
          _events.add(const RequestClosed(cancelledByClient: false));
          _dropRequest(request.id);
        case Error():
      }
    }
    return _readable(result);
  }

  void _announceTrip(String requestId) {
    // Llega por hasta tres caminos (aceptar, la tarjeta abierta y los viajes
    // asignados): se navega una sola vez.
    if (_disposed || !_announcedTrips.add(requestId)) return;
    _leaveMap();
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

  /// Por qué [fare] no sirve como contraoferta, o `null` si sirve.
  static String? validateCounteroffer(int fare) =>
      fare > 0 ? null : 'Ingresa un valor válido';

  void _notify() {
    if (_disposed) return;
    final settled =
        _locationSettled && (!_online || _requestsSettled) || _entryExpired;
    // Sin perfil no se sabe ni si está conectado: eso se espera siempre.
    if (!isReady && isProfileLoaded && settled) {
      _entryTimer?.cancel();
      _ready.complete();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    // Solo se enciende en [start], junto con el perfil.
    if (_profileSub != null) _support.stopWatchingReplies();
    _presenceTimer?.cancel();
    _liveTimer?.cancel();
    _phaseTimer?.cancel();
    _entryTimer?.cancel();
    unawaited(_nameSub?.cancel());
    unawaited(_penaltySub?.cancel());
    unawaited(_statusSub?.cancel());
    unawaited(_programSub?.cancel());
    unawaited(_profileSub?.cancel());
    unawaited(_assignedSub?.cancel());
    unawaited(_requestsSub?.cancel());
    unawaited(_availabilitySub?.cancel());
    unawaited(_events.close());
    for (final command in [toggleConnection, accept, sendCounteroffer]) {
      command.removeListener(_notify);
    }
    super.dispose();
  }
}
