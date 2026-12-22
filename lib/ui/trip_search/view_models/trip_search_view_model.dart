import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/fare_rules.dart' as fare_rules;
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Hitos del contador que la vista tiene que atender. De un solo uso (la
/// vista lo consume con [TripSearchViewModel.consumeEvent]): con banderas
/// sueltas, dos hitos cercanos se pisaban.
enum SearchEvent {
  /// Toca proponerle al cliente cambiar el valor de la oferta.
  suggestNewOffer,

  /// La propuesta quedó sin respuesta: la búsqueda se cancela sola.
  cancelForInactivity,
}

/// "Buscando conductor": sigue la solicitud en vivo, muestra los conductores
/// cercanos y las contraofertas, y cancela sola si el cliente la abandona.
class TripSearchViewModel extends ChangeNotifier {
  TripSearchViewModel({
    required this.requestId,
    required TripRequestRepository trips,
    required DriverPresenceRepository presence,
    required TripAlertsRepository alerts,
    required SessionRepository session,
    required RouteRepository routes,
    required LocationRepository location,
    required AuthRepository auth,
    Coordinates? pickup,
  }) : _trips = trips,
       _presence = presence,
       _alerts = alerts,
       _session = session,
       _routes = routes,
       _location = location,
       _auth = auth,
       _pickup = pickup {
    changeFare = Command1(_changeFare)..addListener(_notify);
    changeVehicle = Command1(_changeVehicle)..addListener(_notify);
    acceptOffer = Command1(_acceptOffer)..addListener(_notify);
    rejectOffer = Command1(_rejectOffer)..addListener(_notify);
    cancel = Command0(_cancel)..addListener(_notify);
    enableNotify = Command0(_enableNotify)..addListener(_notify);
    editOffer = Command1(_editOffer)..addListener(_notify);
  }

  final String requestId;
  final TripRequestRepository _trips;
  final DriverPresenceRepository _presence;
  final TripAlertsRepository _alerts;
  final SessionRepository _session;
  final RouteRepository _routes;
  final LocationRepository _location;
  final AuthRepository _auth;

  /// A los 3 min se pregunta qué hacer: cambiar la oferta, seguir buscando
  /// o que le avisen.
  static const int firstSuggestionSeconds = 180;

  /// Tras cada respuesta, la pregunta vuelve a los 5 min.
  static const int suggestionIntervalSeconds = 300;

  /// Lo que cancela es el SILENCIO, no el reloj: mientras el cliente
  /// conteste, la búsqueda sigue. Una búsqueda que nadie atiende le aparece
  /// a los conductores como un viaje que nadie va a tomar.
  static const int unansweredCancelSeconds = 300;

  static const Duration _backgroundCancel = Duration(minutes: 6);

  /// Tras cerrar la app: tiempo para que la escritura alcance a salir.
  static const Duration _detachedCancel = Duration(seconds: 2);

  late final Command1<void, double> changeFare;
  late final Command1<void, VehicleType> changeVehicle;
  late final Command1<void, String> acceptOffer;
  late final Command1<void, String> rejectOffer;
  late final Command0<void> cancel;

  /// "Avísame cuando haya un conductor".
  late final Command0<void> enableNotify;

  /// Vehículo y valor a la vez ("Editar oferta").
  late final Command1<void, ({VehicleType vehicle, String digits})> editOffer;

  TripSearch? _search;
  Coordinates? _pickup;
  List<Coordinates> _route = const [];
  double? _routeKm;
  bool _loadingRoute = false;
  List<ConnectedDriver> _drivers = const [];
  bool _driversLoaded = false;
  int _seconds = 0;
  bool _ended = false;
  bool _disposed = false;

  // Ofertas rechazadas (conductor:valor): no vuelven a mostrarse ni avisarse.
  // Si el mismo conductor manda otro precio, es otra oferta y sí aparece.
  final _rejected = <String>{};
  final _notified = <String>{};

  StreamSubscription<TripSearch?>? _searchSub;
  StreamSubscription<List<ConnectedDriver>>? _driversSub;
  Timer? _ticker;
  Timer? _backgroundTimer;
  Timer? _detachedTimer;
  bool _assignedHandled = false;
  bool _endedHandled = false;

  int? _nextSuggestionAt;
  int? _waitingAnswerSince;
  SearchEvent? _pendingEvent;

  Coordinates? get pickup => _pickup;
  Coordinates? get destination => _search?.destination;
  List<Coordinates> get route => _route;
  bool get isLoadingRoute => _loadingRoute;
  double get fare => _search?.fare ?? 0;
  VehicleType get vehicle => _search?.vehicle ?? VehicleType.carro;
  int? get notifiedDrivers => _search?.notifiedDrivers;
  int get driverViews => _search?.driverViews ?? 0;
  bool get notifyWhenFound => _search?.notifyWhenFound ?? false;
  int get seconds => _seconds;
  String get userId => _auth.currentUserId ?? '';

  /// Ya salió por algún camino (asignado, cancelado, aviso): los relojes y
  /// los hitos no deben actuar sobre una solicitud cerrada.
  bool get ended => _ended;
  SearchEvent? get pendingEvent => _pendingEvent;
  bool get driversLoaded => _driversLoaded;

  /// Pendientes, sin las ya rechazadas, la más barata primero.
  List<Counteroffer> get offers {
    final list = [
      for (final o in _search?.offers ?? const <Counteroffer>[])
        if (!_rejected.contains(o.key)) o,
    ]..sort((a, b) => a.fare.compareTo(b.fare));
    return list;
  }

  /// Los que siguen activos AHORA. Se filtra al leer, no al recibir: los
  /// datos solo llegan cuando alguien escribe, y el último conductor en irse
  /// quedaría dibujado para siempre. La vista se redibuja cada segundo.
  List<ConnectedDriver> get activeDrivers {
    final now = DateTime.now();
    return [
      for (final d in _drivers)
        if (now.difference(d.seenAt) <= ConnectedDriver.freshness) d,
    ];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Empieza a seguir la solicitud, los conductores y el contador.
  /// [onAssigned] y [onEnded] se llaman una sola vez: un segundo disparo
  /// navegaba dos veces y Flutter cerraba la app.
  void start({
    required Future<void> Function() onAssigned,
    required Future<void> Function(String status) onEnded,
  }) {
    unawaited(_session.rememberActiveTrip(requestId));
    _alerts.screenOpened(requestId);
    _searchSub = _trips
        .watch(requestId)
        .listen(
          (search) => _onSearch(search, onAssigned, onEnded),
          onError: (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'trip_search'),
        );
    _driversSub = _presence.watch().listen(
      (drivers) {
        _drivers = drivers;
        _driversLoaded = true;
        _notify();
      },
      onError: (Object e, StackTrace st) =>
          ErrorReporter.report(e, st, reason: 'trip_search: conductores'),
    );
    _startTicker();
    if (_pickup == null) unawaited(_locatePickup());
  }

  Future<void> _onSearch(
    TripSearch? search,
    Future<void> Function() onAssigned,
    Future<void> Function(String status) onEnded,
  ) async {
    // Documento borrado: para el cliente es una cancelación.
    if (search == null) return _end(SolicitudEstado.cancelado, onEnded);
    _search = search;
    _alertNewOffers();
    _notify();
    unawaited(_traceRoute());

    if (SolicitudEstado.isTerminal(search.status)) {
      return _end(search.status, onEnded);
    }
    if (_assignedHandled || search.status != SolicitudEstado.asignado) return;
    _assignedHandled = true;
    await _alerts.driverAssigned(requestId);
    try {
      await onAssigned();
    } catch (e, st) {
      _assignedHandled = false;
      ErrorReporter.report(e, st, reason: 'trip_search: asignado');
    }
  }

  /// Si ya se fue al viaje, un estado terminal posterior (p. ej. completado)
  /// no lo saca: de eso se encarga la pantalla del viaje.
  void _end(String status, Future<void> Function(String status) onEnded) {
    if (_endedHandled || _assignedHandled) return;
    _endedHandled = true;
    unawaited(
      onEnded(status).catchError(
        (Object e, StackTrace st) =>
            ErrorReporter.report(e, st, reason: 'trip_search: fin'),
      ),
    );
  }

  /// Un solo aviso por tanda de ofertas nuevas, no uno por oferta.
  void _alertNewOffers() {
    final fresh = [
      for (final o in offers)
        if (_notified.add(o.key)) o.fare,
    ];
    if (fresh.isNotEmpty) unawaited(_alerts.counteroffers(requestId, fresh));
  }

  Future<void> _locatePickup() async {
    final cached = await _location.lastKnownPosition();
    if (cached != null && !_disposed) {
      _pickup = cached;
      _notify();
      unawaited(_traceRoute());
    }
    final fresh = await _location.currentPosition();
    if (fresh == null || _disposed) return;
    _pickup = fresh;
    _notify();
    unawaited(_location.rememberPosition(fresh));
    unawaited(_traceRoute());
  }

  /// Una sola vez, apenas se conocen recogida y destino.
  Future<void> _traceRoute() async {
    final from = _pickup;
    final to = destination;
    if (from == null || to == null || _loadingRoute || _route.isNotEmpty) {
      return;
    }
    _loadingRoute = true;
    _notify();
    final result = await _routes.trace(from, to);
    _loadingRoute = false;
    if (result case Ok(:final value)) {
      _route = value.points;
      _routeKm = value.distanceKm;
    }
    _notify();
  }

  /// `null` si [digits] es un valor aceptable; si no, el motivo.
  String? validateFare(String digits, {VehicleType? type}) =>
      fare_rules.validateFare(
        digits,
        type: type ?? vehicle,
        distanceKm: _routeKm,
        // Sin ruta, el techo no puede rechazar lo que ya se aceptó al crear.
        floor: fare.round(),
      );

  /// El valor actual para el vehículo de la solicitud; para el otro, su
  /// precio sugerido según la distancia.
  String fareFor(VehicleType type) => type == vehicle && fare > 0
      ? fare.round().toString()
      : fare_rules.suggestedFare(type, distanceKm: _routeKm).toString();

  // ── Escrituras ───────────────────────────────────────────────────────────

  Future<Result<void>> _changeFare(double value) =>
      _trips.changeFare(requestId, value);

  Future<Result<void>> _changeVehicle(VehicleType value) async {
    if (value == vehicle) return const Result.ok(null);
    return _trips.changeVehicle(requestId, value);
  }

  Future<Result<void>> _editOffer(
    ({VehicleType vehicle, String digits}) offer,
  ) async {
    if (offer.vehicle != vehicle) {
      final result = await _trips.changeVehicle(requestId, offer.vehicle);
      if (result is Error) return result;
    }
    final value = double.parse(offer.digits.replaceAll(RegExp(r'[^0-9]'), ''));
    if (value == fare) return const Result.ok(null);
    return _trips.changeFare(requestId, value);
  }

  Future<Result<void>> _acceptOffer(String driverId) async {
    final result = await _trips.acceptOffer(requestId, driverId);
    // Ya no se puede aceptar (la retiró o ese conductor ya no puede tomar
    // viajes): sale de la lista para que elija otra.
    if (result case Error(error: OfferUnavailableException())) {
      _hideOffersOf(driverId);
    }
    return result;
  }

  /// Por qué no se pudo aceptar la última oferta; `null` si no falló.
  String? get acceptOfferError => switch (acceptOffer.result) {
    Error(error: final AppException e) => e.message,
    Error() => 'No se pudo aceptar la oferta.',
    _ => null,
  };

  void _hideOffersOf(String driverId) {
    for (final o in _search?.offers ?? const <Counteroffer>[]) {
      if (o.driverId == driverId) _rejected.add(o.key);
    }
    _notify();
  }

  Future<Result<void>> _rejectOffer(String driverId) async {
    _hideOffersOf(driverId);
    return _trips.rejectOffer(requestId, driverId);
  }

  Future<Result<void>> _cancel() async {
    // Antes de escribir: el push puede llegar antes de que termine.
    _alerts.searchCancelled(requestId);
    final result = await _trips.cancel(requestId);
    await _session.forgetActiveTrip();
    return result;
  }

  /// Con "Avísame" salir de la app ya no cancela: se saca de la sesión
  /// activa (la lee el vigilante de cierre) y se apagan los relojes.
  Future<Result<void>> _enableNotify() async {
    final result = await _trips.enableNotify(requestId);
    if (result is Ok) {
      _backgroundTimer?.cancel();
      _detachedTimer?.cancel();
      _waitingAnswerSince = null;
      await _session.forgetActiveTrip();
    }
    return result;
  }

  /// Cancela por abandono. `null` si canceló; si no, el estado que encontró
  /// (un conductor pudo aceptar un instante antes: no sacar al cliente de
  /// ese viaje).
  Future<String?> cancelForInactivity() async {
    final result = await _trips.cancelForInactivity(requestId);
    await _session.forgetActiveTrip();
    if (result case Ok(:final value)) {
      if (value == null) await _alerts.cancelledForInactivity(requestId);
      return value;
    }
    return null;
  }

  // ── Contador e hitos ─────────────────────────────────────────────────────

  void _startTicker() {
    _ticker?.cancel();
    _seconds = 0;
    _nextSuggestionAt = firstSuggestionSeconds;
    _waitingAnswerSince = null;
    _pendingEvent = null;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      _seconds++;
      _checkMilestones();
      // Al final: la vista se entera en el mismo tick que se levanta el hito.
      _notify();
    });
  }

  void _checkMilestones() {
    // Con "Avísame" el cliente ya contestó y el plazo es del servidor.
    if (_ended || notifyWhenFound) return;
    final waiting = _waitingAnswerSince;
    if (waiting != null) {
      if (_seconds - waiting >= unansweredCancelSeconds) {
        _waitingAnswerSince = null;
        _pendingEvent = SearchEvent.cancelForInactivity;
      }
      return;
    }
    final next = _nextSuggestionAt;
    if (next == null) {
      // La vista no pudo mostrar el diálogo (otro modal encima): se reagenda
      // en vez de quedar inerte, y sin reloj de cancelación corriendo detrás
      // de un diálogo que el cliente nunca vio.
      _nextSuggestionAt = _seconds + suggestionIntervalSeconds;
      return;
    }
    if (_seconds >= next) {
      _nextSuggestionAt = null;
      unawaited(_alerts.suggestNewOffer());
      _pendingEvent = SearchEvent.suggestNewOffer;
    }
  }

  /// La vista lo marca atendido apenas lo lee.
  void consumeEvent() => _pendingEvent = null;

  /// El diálogo quedó EN PANTALLA: recién ahí corre el plazo de silencio.
  void suggestionShown() {
    if (_ended) return;
    _nextSuggestionAt = null;
    _waitingAnswerSince = _seconds;
  }

  /// El cliente contestó: se apaga la cuenta y se agenda la próxima.
  void suggestionAnswered() {
    if (_ended) return;
    _waitingAnswerSince = null;
    _nextSuggestionAt = _seconds + suggestionIntervalSeconds;
  }

  // ── Ciclo de vida ────────────────────────────────────────────────────────

  void onLifecycle(AppLifecycleState state) {
    // Con "Avísame" salir de la app es justo lo que el cliente quería.
    if (_ended || notifyWhenFound) return;
    switch (state) {
      case AppLifecycleState.detached:
        _detachedTimer?.cancel();
        _detachedTimer = Timer(_detachedCancel, _cancelIfStillHere);
      case AppLifecycleState.paused || AppLifecycleState.hidden:
        _backgroundTimer?.cancel();
        _backgroundTimer = Timer(_backgroundCancel, _cancelIfStillHere);
      case AppLifecycleState.resumed:
        _backgroundTimer?.cancel();
        _detachedTimer?.cancel();
      case AppLifecycleState.inactive:
        break;
    }
  }

  void _cancelIfStillHere() {
    if (!_ended) unawaited(cancelForInactivity());
  }

  /// Algún camino ya sacó al cliente de aquí: apaga relojes de abandono.
  void markEnded() {
    _ended = true;
    _backgroundTimer?.cancel();
    _detachedTimer?.cancel();
  }

  /// Deja de seguir la solicitud. Antes de escribir `cancelado`: si no, el
  /// listener ve su propia escritura y dispara una segunda salida.
  Future<void> stopWatching() async {
    final sub = _searchSub;
    _searchSub = null;
    await sub?.cancel();
  }

  /// Apaga el contador y los conductores. La navegación al viaje es `push`
  /// y esta pantalla sigue montada debajo durante todo el viaje.
  void stopTracking() {
    _ticker?.cancel();
    _driversSub?.cancel();
  }

  @override
  void dispose() {
    _disposed = true;
    _alerts.screenClosed(requestId);
    _searchSub?.cancel();
    _driversSub?.cancel();
    _ticker?.cancel();
    _backgroundTimer?.cancel();
    _detachedTimer?.cancel();
    // Los Command no se disponen: si la vista se cierra con uno corriendo,
    // su último aviso reventaría.
    for (final c in [
      changeFare,
      changeVehicle,
      acceptOffer,
      rejectOffer,
      cancel,
      enableNotify,
      editOffer,
    ]) {
      c.removeListener(_notify);
    }
    super.dispose();
  }
}
