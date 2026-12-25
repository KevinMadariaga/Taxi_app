import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/validators/vehiculo_validator.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/penalty.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/server_clock.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/waiting_countdown.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/core/trip_route_math.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_movement.dart';

/// El viaje del lado del cliente, de `asignado` a `completado`: dónde viene el
/// conductor, cuánto falta y qué tiene que hacer el pasajero.
class ClientTripViewModel extends ChangeNotifier {
  ClientTripViewModel({
    required this.tripId,
    required TripRepository trips,
    required RouteRepository routes,
    required TripCacheRepository cache,
    required TripAlertsRepository alerts,
    required ExternalAppsRepository externalApps,
    required PenaltyRepository penalties,
    required this.chat,
    DriverMovement? movement,
    DateTime Function()? now,
  }) : _trips = trips,
       _routes = routes,
       _cache = cache,
       _alerts = alerts,
       _externalApps = externalApps,
       _penalties = penalties,
       _movement = movement ?? DriverMovement(),
       _now = now ?? DateTime.now {
    confirmOnMyWay = Command0(_confirmOnMyWay)..addListener(_notify);
    cancel = Command1(
      (reason) => _trips.cancelAsClient(
        tripId,
        reason: reason,
        penaltyNotified: cancelHasPenalty(reason),
      ),
    );
    extendWait = Command0(() => _trips.extendWait(tripId, asClient: true))
      ..addListener(_notify);
    changePayment = Command1(
      (method) => _trips.setPaymentMethod(tripId, method),
    );
  }

  final String tripId;
  final TripRepository _trips;
  final RouteRepository _routes;
  final TripCacheRepository _cache;
  final TripAlertsRepository _alerts;
  final ExternalAppsRepository _externalApps;
  final PenaltyRepository _penalties;
  final DriverMovement _movement;
  final DateTime Function() _now;
  late final _clock = ServerClock(_now);
  final _math = const TripRouteMath();

  final TripChatViewModel chat;

  /// "Voy en camino" al vehículo.
  late final Command0<void> confirmOnMyWay;

  /// Con el motivo, si se canceló ya a bordo.
  late final Command1<void, String?> cancel;

  /// Pedir 3 minutos más: solo una vez por viaje.
  late final Command0<void> extendWait;
  late final Command1<void, String> changePayment;

  bool get canExtendWait => trip?.clientExtendedWait == false;

  Trip? trip;

  /// Se lo dicta al conductor; `null` si aún no hay o ya se validó.
  String? pickupCode;

  double? distanceMeters;
  Duration? eta;

  /// El conductor llegó y espera la confirmación del cliente. Quien cancela al
  /// acabarse el tiempo es el teléfono del conductor: aquí solo se muestra.
  bool waitingVisible = false;
  final waitingSeconds = ValueNotifier<int>(180);

  StreamSubscription<Trip>? _tripSub;
  StreamSubscription<PickupCode?>? _codeSub;

  /// Cada cambio del viaje espera a que termine el anterior. Sueltos, uno se
  /// adelantaba mientras el otro trazaba la ruta y el vehículo saltaba hacia
  /// atrás.
  Future<void> _processing = Future.value();
  Timer? _waitingTimer;
  String? _lastStatus;
  DateTime? _lastTickNotified;
  DateTime? _lastProgressAlert;
  bool _nearbyAlerted = false;
  bool _disposed = false;

  // Ruta del tramo actual.
  bool _tracing = false;
  bool _traced = false;
  double _legMeters = 0;
  DateTime? _lastRetrace;
  List<LatLng>? _measuredRoute;

  ValueListenable<LatLng?> get driverPosition => _movement.positionNotifier;
  ValueListenable<double?> get driverHeading => _movement.headingNotifier;
  ValueListenable<List<LatLng>> get remainingRoute =>
      _movement.remainingRoutePointsNotifier;

  bool get loading => trip == null;
  String? get status => trip?.status;

  /// Con el pasajero a bordo, hacia el destino.
  bool get onBoard => status == SolicitudEstado.enRuta;

  /// Hacia dónde va el conductor ahora. Sin coordenadas del destino se queda
  /// con la recogida, para no perder el mapa.
  LatLng? get target {
    final pickup = trip?.client.position;
    return (onBoard ? trip?.destination ?? pickup : pickup)?.latLng;
  }

  String get targetAddress =>
      (onBoard ? trip?.destinationAddress : trip?.client.address) ?? '';

  String get distanceText => distanceMeters == null
      ? '--'
      : MapHelper.formatDistanceMeters(distanceMeters!);
  String get etaText => eta == null ? '--' : formatEta(eta!);

  /// Avance del tramo actual, de 0 a 1.
  double get progress {
    if (_legMeters <= 0) return 0;
    final left = distanceMeters ?? _legMeters;
    return ((_legMeters - left) / _legMeters).clamp(0.0, 1.0);
  }

  String get driverName {
    final name = trip?.driver.name ?? '';
    return name.isEmpty ? 'Conductor' : name;
  }

  String get vehicleDescription => VehiculoValidator.descripcion(
    trip?.driver.vehicleModel,
    trip?.driver.vehicleColor,
  );

  /// Cancelar por [reason] le costará en el siguiente viaje.
  bool cancelHasPenalty(String? reason) =>
      onBoard && !clientExemptReasons.contains(reason);

  /// La primera cancelación en ruta solo avisa; la segunda se cobra.
  Future<OnBoardCancel> onBoardCancel() =>
      _penalties.onBoardCancel(trip?.client.id ?? '', asDriver: false);

  /// El viaje se borró o ya no se puede leer: no hay nada que mostrar.
  bool _unavailable = false;

  bool get shouldExit =>
      _unavailable ||
      status == SolicitudEstado.cancelado ||
      status == SolicitudEstado.completado ||
      status == SolicitudEstado.sinRespuesta;

  Future<void> init() async {
    _alerts.screenOpened(tripId);
    unawaited(_cache.screenOpened(asDriver: false));
    _movement.onTick = _onMovementTick;
    _movement.onSnap = () {
      _measure();
      _lastTickNotified = _now();
      _notify();
    };
    await _restoreRoute();
    // Se pudo salir de la pantalla mientras se leía el teléfono.
    if (_disposed) return;

    _tripSub = _trips.watch(tripId).listen((incoming) {
      _processing = _processing
          .then((_) => _onTrip(incoming))
          .catchError(
            (Object e, StackTrace st) =>
                ErrorReporter.report(e, st, reason: 'client_trip: cambio'),
          );
    }, onError: _onTripError);
    _codeSub = _trips.watchPickupCode(tripId).listen((code) {
      pickupCode = code == null || code.validated ? null : code.code;
      _alertProgress(force: true);
      _notify();
    }, onError: _reportStream);
    chat.addListener(_notify);
    chat.init();
  }

  void _onTripError(Object e, StackTrace st) {
    if (e is! TripUnavailableException) return _reportStream(e, st);
    if (shouldExit) return;
    _unavailable = true;
    unawaited(_cache.forget(tripId));
    _notify();
  }

  void _reportStream(Object e, StackTrace st) =>
      ErrorReporter.report(e, st, reason: 'client_trip: lectura');

  /// En segundo plano el mapa no tiene dónde dibujar: se detiene la animación.
  void onPaused() {
    _movement.pause();
  }

  void onResumed() {
    _movement.resume(trip?.driver.position?.latLng);
    // Con la app dormida la cuenta atrás se detiene.
    if (waitingVisible) _syncWaiting();
  }

  /// La última ruta guardada evita el mapa vacío hasta que responda la red; la
  /// reemplaza la primera que se trace.
  Future<void> _restoreRoute() async {
    final saved = await _cache.readRoute(tripId);
    if (saved == null || _disposed) return;
    _movement.setFullRoute(
      _math.densifyPolyline([for (final p in saved.points) p.latLng]),
    );
    _legMeters = saved.distanceKm * 1000;
    distanceMeters = _legMeters;
    eta = etaForDistance(_legMeters);
    _notify();
  }

  Future<void> _onTrip(Trip incoming) async {
    if (_disposed) return;
    trip = incoming;
    _clock.observe(incoming.serverTime);
    if (waitingVisible) _syncWaiting();
    _notify();

    if (SolicitudEstado.isTerminal(incoming.status)) {
      unawaited(_cache.forget(tripId));
    } else if (SolicitudEstado.isSesionActiva(incoming.status)) {
      unawaited(_cache.remember(incoming.id));
    }

    // Antes que la posición: al arrancar el tramo al destino hay que tener su
    // ruta, o el vehículo se ajusta a la de la recogida.
    await _onStatus(incoming.status);
    if (_disposed) return;
    _onDriverPosition(incoming.driver.position?.latLng);
    if (!_traced) await _traceRoute();

    // También aquí: los pasos del movimiento no llegan si el conductor está
    // quieto, y la pantalla bloqueada se quedaba sin el aviso.
    _alertProgress();
  }

  Future<void> _onStatus(String status) async {
    final previous = _lastStatus;
    if (previous == status) return;
    _lastStatus = status;

    if (status == SolicitudEstado.enRuta && previous != null) {
      _traced = false;
      _legMeters = 0;
      await _traceRoute();
    }
    status == SolicitudEstado.enEspera ? _openWaiting() : _closeWaiting();
    _alertProgress(force: true);
  }

  Future<bool> callEmergency() => _externalApps.dial('123');

  // ── Posición y ruta ────────────────────────────────────────────────────

  void _onDriverPosition(LatLng? position) {
    if (position == null) return;
    _alertNearby(position);

    final offRoute = _movement.distanceToRoute(position) ?? 0;
    final now = _now();
    final canRetrace =
        _lastRetrace == null || now.difference(_lastRetrace!).inSeconds >= 8;
    if (offRoute > 40 && canRetrace) {
      _lastRetrace = now;
      unawaited(_traceRoute());
    }
    _movement.enqueueTarget(position);
  }

  Future<void> _traceRoute() async {
    final from = trip?.driver.position?.latLng;
    final to = target;
    if (from == null || to == null || _tracing) return;

    _tracing = true;
    final traced = await _routes.traceRoad(from.coordinates, to.coordinates);
    _tracing = false;
    if (_disposed) return;
    // Con un solo punto no hay camino: distancia y tiempo quedarían en cero.
    // Y si ya se cambió de tramo, esta ruta es la del anterior. En los dos
    // casos se reintenta con el próximo punto del GPS.
    if (traced is! Ok<List<Coordinates>> ||
        traced.value.length < 2 ||
        target != to) {
      return;
    }

    final points = [for (final p in traced.value) p.latLng];
    _legMeters = MapHelper.routeDistanceMeters(points);
    _movement.setFullRoute(_math.densifyPolyline(points));
    _movement.publishRemainingRoute(
      _movement.currentPosition ?? from,
      force: true,
    );
    final left = MapHelper.routeDistanceMeters(remainingRoute.value);
    distanceMeters = left > 0 ? left : _legMeters;
    eta = etaForDistance(distanceMeters!);
    _traced = true;
    unawaited(
      _cache.saveRoute(
        tripId,
        RouteInfo(points: traced.value, distanceKm: _legMeters / 1000),
      ),
    );
    _notify();
  }

  /// Cada 50 ms mientras el vehículo se mueve en pantalla: las tarjetas solo
  /// se redibujan dos veces por segundo.
  void _onMovementTick() {
    _measure();
    _alertProgress();
    final now = _now();
    final last = _lastTickNotified;
    if (last != null && now.difference(last).inMilliseconds < 500) return;
    _lastTickNotified = now;
    _notify();
  }

  /// Distancia y tiempo con lo que falta de la ruta, sin pedir otra.
  void _measure() {
    final route = remainingRoute.value;
    if (route.length >= 2) {
      // La lista solo cambia unas veces por segundo: no se vuelve a sumar.
      if (identical(route, _measuredRoute)) return;
      _measuredRoute = route;
      distanceMeters = MapHelper.routeDistanceMeters(route);
    } else {
      _measuredRoute = null;
      final from = driverPosition.value;
      final to = target;
      if (from == null || to == null) return;
      distanceMeters = _math.haversineMeters(from, to);
    }
    eta = etaForDistance(distanceMeters!);
  }

  // ── Avisos ─────────────────────────────────────────────────────────────

  /// Tiempo y distancia en la bandeja, también con la pantalla bloqueada.
  /// Cada 10 s: más seguido gasta batería sin que se note.
  void _alertProgress({bool force = false}) {
    if (_disposed || shouldExit) return;
    final content = progressAlert;
    if (content == null) return;
    final now = _now();
    final last = _lastProgressAlert;
    if (!force && last != null && now.difference(last).inSeconds < 10) return;
    _lastProgressAlert = now;
    unawaited(
      _alerts.tripProgress(
        tripId: tripId,
        title: content.title,
        body: content.body,
        progress: content.progress,
        pickup: !onBoard,
      ),
    );
  }

  /// Lo que se ve en la pantalla de bloqueo. Mismos textos que
  /// `functions/llegada_en_vivo.js`, que la actualiza con la app dormida.
  ({String title, String body, double progress})? get progressAlert {
    final driver = trip?.driver;
    final plate = driver?.plate.trim() ?? '';
    final s = status;
    if (s == SolicitudEstado.enEspera || s == SolicitudEstado.enCamino) {
      final code = pickupCode;
      return (
        title: 'Tu conductor llegó',
        body: _join(['Te espera', plate, if (code != null) 'Código $code']),
        progress: 1,
      );
    }
    if (distanceMeters == null) return null;
    if (s == SolicitudEstado.enRuta) {
      return (
        title: 'En camino a tu destino',
        body: '$etaText · $distanceText restantes',
        progress: progress,
      );
    }
    if (s != SolicitudEstado.asignado) return null;
    final vehicle = [
      driver?.vehicleModel,
      driver?.vehicleColor,
    ].map((p) => (p ?? '').trim()).where((p) => p.isNotEmpty).join(' ');
    return (
      title: 'Llega en $etaText · $distanceText',
      body: _join([driverName, vehicle, plate]),
      progress: progress,
    );
  }

  static String _join(List<String> parts) =>
      parts.where((p) => p.isNotEmpty).join(' · ');

  /// Una vez, a 80 m o 5 minutos del punto de recogida. Mismo criterio que
  /// `onConductorProximidadCliente` (functions), que avisa si esta pantalla
  /// está cerrada.
  void _alertNearby(LatLng driver) {
    final pickup = trip?.client.position?.latLng;
    if (_nearbyAlerted || onBoard || pickup == null) return;
    final close = _math.haversineMeters(driver, pickup) <= 80;
    final soon = eta != null && eta! <= const Duration(minutes: 5);
    if (!close && !soon) return;
    _nearbyAlerted = true;
    unawaited(_alerts.driverNearby(tripId));
  }

  // ── Espera ─────────────────────────────────────────────────────────────

  void _openWaiting() {
    if (waitingVisible) return;
    waitingVisible = true;
    _syncWaiting();
    _waitingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      // En cero sigue viva: pueden dar más tiempo.
      if (waitingSeconds.value > 0) waitingSeconds.value--;
    });
    _notify();
  }

  void _syncWaiting() => waitingSeconds.value = waitingSecondsLeft(
    since: trip?.waitingSince,
    now: _clock.now(),
  );

  void _closeWaiting() {
    if (!waitingVisible) return;
    waitingVisible = false;
    _waitingTimer?.cancel();
    _notify();
  }

  Future<Result<void>> _confirmOnMyWay() async {
    final result = await _trips.confirmOnMyWay(tripId);
    if (result is Ok && !_disposed) _closeWaiting();
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tripSub?.cancel();
    _codeSub?.cancel();
    _waitingTimer?.cancel();
    confirmOnMyWay.removeListener(_notify);
    extendWait.removeListener(_notify);
    waitingSeconds.dispose();
    chat.dispose();
    _movement.dispose();
    _alerts.screenClosed(tripId);
    // Que no se acumulen los avisos de un viaje que ya terminó.
    unawaited(_alerts.clearAll());
    super.dispose();
  }
}
