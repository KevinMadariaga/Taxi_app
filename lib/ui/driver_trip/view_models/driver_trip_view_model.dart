import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/driver_tracking/driver_tracking_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/data/repositories/route/route_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/data/repositories/trip_alerts/trip_alerts_repository.dart';
import 'package:taxi_app/data/repositories/trip_cache/trip_cache_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/server_clock.dart';
import 'package:taxi_app/domain/models/penalty.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

import 'driver_leg.dart';
import 'pickup_wait.dart';
import 'trip_simulation.dart';

/// Por qué terminó lejos del destino y a cuántos metros (`null` sin medir).
typedef FinishElsewhere = ({String reason, double? meters});

/// El viaje del lado del conductor, de `asignado` a `completado`: recoger al
/// cliente, pedirle el código y llevarlo, enviando su posición.
class DriverTripViewModel extends ChangeNotifier {
  DriverTripViewModel({
    required this.tripId,
    required this.driverId,
    required TripRepository trips,
    required RouteRepository routes,
    required UserRepository users,
    required DriverTrackingRepository tracking,
    required TripCacheRepository cache,
    required TripAlertsRepository alerts,
    required ExternalAppsRepository externalApps,
    required DriverPauseRepository pauses,
    required PenaltyRepository penalties,
    required this.chat,
    DateTime Function()? now,
  }) : _trips = trips,
       _routes = routes,
       _users = users,
       _tracking = tracking.open(tripId: tripId),
       _cache = cache,
       _alerts = alerts,
       _externalApps = externalApps,
       _pauses = pauses,
       _penalties = penalties,
       _now = now ?? DateTime.now {
    reportArrival = Command0(_reportArrival)..addListener(_notify);
    finish = Command1(_finish)..addListener(_notify);
    cancel = Command1(_cancel)..addListener(_notify);
    extendWait = Command0(() => _trips.extendWait(tripId, asClient: false))
      ..addListener(_notify);
    wait = PickupWait(
      onChange: _notify,
      onTimeout: () => unawaited(_markNoResponse()),
      now: _clock.now,
    );
  }

  final String tripId;
  final String driverId;
  final TripRepository _trips;
  final RouteRepository _routes;
  final UserRepository _users;
  final TripTracking _tracking;
  final TripCacheRepository _cache;
  final TripAlertsRepository _alerts;
  final ExternalAppsRepository _externalApps;
  final DriverPauseRepository _pauses;
  final PenaltyRepository _penalties;
  final DateTime Function() _now;
  late final _clock = ServerClock(_now);

  final TripChatViewModel chat;

  late final Command0<void> reportArrival;

  /// Lejos del destino recibe por qué y a cuántos metros; en él, `null`.
  late final Command1<void, FinishElsewhere?> finish;

  /// Recibe el motivo.
  late final Command1<void, String> cancel;

  /// Darle 3 minutos más al cliente.
  late final Command0<void> extendWait;

  late final PickupWait wait;
  final leg = DriverLeg();

  Trip? trip;
  bool loading = true;
  bool arrivalReported = false;

  /// El viaje terminó, se canceló o ya no está: la pantalla debe salir.
  bool shouldExit = false;
  String? exitMessage;

  StreamSubscription<Trip>? _tripSub;
  StreamSubscription<DriverProfile>? _profileSub;
  StreamSubscription<Coordinates>? _positionSub;
  LatLng? _position;
  DriverProfile? _profile;
  String? _lastStatus;
  String? _lastPayment;
  String? _error;
  String? _paymentChange;
  bool _tracing = false;
  DateTime? _lastTrace;
  bool _validating = false;
  bool _cancelledByMe = false;
  bool _inBackground = false;
  bool _disposed = false;

  String? get status => trip?.status;

  /// Con el pasajero a bordo, hacia el destino.
  bool get onBoard => status == SolicitudEstado.enRuta;

  /// La del GPS de este teléfono: la del viaje se guarda cada tanto y
  /// solo sirve hasta que llegue el primer punto.
  LatLng? get driverPosition => _position ?? trip?.driver.position?.latLng;
  LatLng? get target =>
      (onBoard ? trip?.destination : trip?.client.position)?.latLng;

  /// Sin la ubicación del destino, el mapa se queda en la recogida.
  LatLng? get mapTarget => target ?? trip?.client.position?.latLng;
  String get targetAddress =>
      (onBoard ? trip?.destinationAddress : trip?.client.address) ?? '';

  String get clientName {
    final name = trip?.client.name ?? '';
    return name.isEmpty ? 'Cliente' : name;
  }

  String get distanceText => leg.distanceMeters == null
      ? '--'
      : MapHelper.formatDistanceMeters(leg.distanceMeters!);
  String get etaText => leg.eta == null ? '--' : formatEta(leg.eta!);

  bool get canReportArrival => leg.canReportArrival(driverPosition, target);
  bool get isAtDestination => leg.isAtDestination(driverPosition, target);

  /// En línea recta; `null` si no se puede medir.
  double? get metersToTarget => leg.metersBetween(driverPosition, target);

  bool _locating = false;

  /// Antes de terminar: con otra app de mapas al frente no se envía la
  /// posición, y la última puede ser de hace varios kilómetros.
  Future<void> refreshPosition() async {
    if (_locating) return;
    _locating = true;
    _notify();
    // Sin red el envío no termina: se sigue con lo que haya.
    await _tracking.sendCurrent().timeout(
      const Duration(seconds: 6),
      onTimeout: () {},
    );
    _locating = false;
    _notify();
  }

  /// Cancelar por [reason] le costará en el siguiente viaje.
  bool cancelHasPenalty(String reason) =>
      onBoard && !driverExemptReasons.contains(reason);

  /// Sigue como cuando abrió cancelar: si el cliente subió entretanto, no vio
  /// la penalización.
  bool canStillCancel({required bool wasOnBoard}) =>
      onBoard == wasOnBoard && !shouldExit;

  /// La primera cancelación en ruta solo avisa; la segunda se cobra.
  Future<OnBoardCancel> onBoardCancel() =>
      _penalties.onBoardCancel(driverId, asDriver: true);

  /// Solo con el viaje activo: después ya no hay qué cancelar.
  bool get canCancel =>
      status != null && SolicitudEstado.isSesionActiva(status!) && !shouldExit;

  bool get busy =>
      _locating ||
      reportArrival.running ||
      finish.running ||
      cancel.running ||
      _validating;

  /// Error por mostrar; se entrega una sola vez.
  String? takeError() {
    final error = _error;
    _error = null;
    return error;
  }

  /// Nuevo método de pago, si el cliente lo cambió; se entrega una sola vez.
  String? takePaymentChange() {
    final change = _paymentChange;
    _paymentChange = null;
    return change;
  }

  Future<void> init() async {
    _alerts.screenOpened(tripId);
    unawaited(_cache.screenOpened(asDriver: true));
    _tripSub = _trips.watch(tripId).listen(_onTrip, onError: _onTripError);
    _profileSub = _users
        .watchDriver(driverId)
        .listen(
          _onProfile,
          onError: (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'driver_trip: perfil'),
        );
    _positionSub = _tracking.positions.listen(_onPosition);
    chat.addListener(_notify);
    chat.init();

    await _startTracking();
    if (kDebugMode && tripSimulationMode.isNotEmpty && !_disposed) {
      unawaited(
        simulateTrip(
          tracking: _tracking,
          target: () => target?.coordinates,
          cancelled: () => _disposed,
        ),
      );
    }
  }

  Future<void> _startTracking() async {
    if (await _tracking.start() case Error(:final error)) {
      _fail('No se pudo compartir tu ubicación. $error');
    }
  }

  /// El cliente solo puede leer la copia de la solicitud: si el conductor
  /// corrige su nombre a mitad del viaje, hay que actualizarla.
  void _onProfile(DriverProfile profile) {
    final before = _profile;
    _profile = profile;
    // El primero ya está en la solicitud: se copió al aceptar.
    if (before == null) return;
    unawaited(_trips.updateDriver(tripId, before: before, after: profile));
  }

  // ── Cambios del viaje ──────────────────────────────────────────────────

  void _onTrip(Trip incoming) {
    // Sin estado, el documento ya no existe. Solo si antes sí existía: sin red
    // y sin copia local, el primero también llega vacío.
    if (incoming.status.isEmpty && (_lastStatus ?? '').isNotEmpty) {
      return _exitUnavailable();
    }
    trip = incoming;
    loading = false;
    _clock.observe(incoming.serverTime);
    if (incoming.status == SolicitudEstado.enEspera) {
      wait.sync(incoming.waitingSince);
    }
    _checkPayment(incoming);
    _measure();

    _onStatus(incoming.status);
    if (shouldExit || SolicitudEstado.isTerminal(incoming.status)) {
      unawaited(_cache.forget(tripId));
    } else if (SolicitudEstado.isSesionActiva(incoming.status)) {
      unawaited(_cache.remember(incoming.id));
    }
    _notify();
    if (!shouldExit) unawaited(_traceRoute());
  }

  void _onPosition(Coordinates position) {
    if (shouldExit) return;
    _position = position.latLng;
    _measure();
    _notify();
    unawaited(_traceRoute());
  }

  void _measure() {
    final from = driverPosition;
    final to = target;
    if (from != null && to != null) leg.measure(from, to);
  }

  void _onTripError(Object error, StackTrace st) {
    loading = false;
    // Borrado o ya de otro conductor: la lectura no vuelve.
    if (error is TripUnavailableException) return _exitUnavailable();
    ErrorReporter.report(error, st, reason: 'driver_trip: lectura');
    _fail('No se pudo cargar el viaje. Revisa tu conexión.');
  }

  void _exitUnavailable() {
    if (shouldExit) return;
    unawaited(_cache.forget(tripId));
    _exit('La solicitud ya no está disponible.');
  }

  void _exit(String? message) {
    shouldExit = true;
    exitMessage = message;
    wait.close();
    // Terminado el viaje nadie espera esos puntos, y las reglas ya no los dejan
    // escribir.
    unawaited(_tracking.stop());
    _notify();
  }

  void _checkPayment(Trip incoming) {
    final current = incoming.paymentMethod.trim();
    final previous = _lastPayment;
    _lastPayment = current;
    if (previous == null ||
        current.isEmpty ||
        previous.toLowerCase() == current.toLowerCase() ||
        SolicitudEstado.isTerminal(incoming.status)) {
      return;
    }
    _paymentChange = current;
    unawaited(_alerts.paymentMethodChanged(tripId, current));
  }

  /// Cancelado en ruta: el aviso se queda, así que se limpia antes de mostrarlo
  /// y no al salir.
  bool _keepAlerts = false;

  Future<void> _notifyCancelled(bool onBoard) async {
    if (onBoard) await _alerts.clearAll();
    await _alerts.cancelledByClient(tripId, onBoard: onBoard);
  }

  void _onStatus(String status) {
    if (_lastStatus == status) return;
    final wasOnBoard = _lastStatus == SolicitudEstado.enRuta;
    _lastStatus = status;
    switch (status) {
      case SolicitudEstado.cancelado:
        if (_cancelledByMe) {
          return _exit('Cancelaste el viaje. El cliente fue notificado.');
        }
        _keepAlerts = wasOnBoard;
        unawaited(_notifyCancelled(wasOnBoard));
        _exit('El cliente canceló la solicitud.');
      case SolicitudEstado.sinRespuesta:
        // Con la app a la vista ya lo dice la pantalla al salir.
        if (_inBackground) unawaited(_alerts.clientNoResponse(tripId));
        _exit(
          'El cliente no respondió a tiempo. La solicitud fue cancelada por '
          'sin respuesta.',
        );
      case SolicitudEstado.completado:
        _exit(null);
      case SolicitudEstado.enRuta:
        wait.close();
        leg.reset();
        unawaited(_tracking.start(onBoard: true));
      case SolicitudEstado.enEspera:
        wait.start(trip?.waitingSince);
      case SolicitudEstado.enCamino:
        wait.confirm();
        unawaited(_alerts.clientOnTheWay(tripId));
      default:
        wait.close();
    }
  }

  // ── Ruta ───────────────────────────────────────────────────────────────

  Future<void> _traceRoute() async {
    final from = driverPosition;
    final to = target;
    if (from == null || to == null || _tracing) return;
    final now = _now();
    final last = _lastTrace;
    final canRetrace = last == null || now.difference(last).inSeconds >= 8;
    if (!leg.needsRoute(to) && !(leg.offRoute && canRetrace)) return;

    _tracing = true;
    _lastTrace = now;
    final traced = await _routes.traceRoad(from.coordinates, to.coordinates);
    _tracing = false;
    // Sin un camino de verdad, o si ya se cambió de tramo, se reintenta con el
    // próximo punto del GPS.
    if (_disposed ||
        traced is! Ok<List<Coordinates>> ||
        traced.value.length < 2 ||
        target != to) {
      return;
    }
    leg.applyRoute(
      [for (final p in traced.value) p.latLng],
      from,
      to,
      start: onBoard ? trip?.client.position?.latLng : null,
    );
    _notify();
  }

  Future<void> openNavigation() async {
    final to = target;
    if (to == null) {
      return _fail(
        'Este viaje no trae la ubicación en el mapa. Guíate por la dirección.',
      );
    }
    if (await _externalApps.openNavigation(to.coordinates) || _disposed) return;
    _fail('No se pudo abrir el mapa de navegación.');
  }

  Future<bool> callEmergency() => _externalApps.dial('123');

  // ── Acciones ───────────────────────────────────────────────────────────

  Future<Result<void>> _reportArrival() async {
    if (arrivalReported) return const Result.ok(null);
    final result = await _trips.reportArrival(tripId);
    arrivalReported = result is Ok;
    // Si no, el cliente lee "llegó" con el vehículo donde iba hace un rato.
    if (arrivalReported) unawaited(_tracking.sendCurrent());
    return _orFail(result, 'No se pudo reportar la llegada.');
  }

  Future<Result<void>> _finish(FinishElsewhere? elsewhere) async {
    if (shouldExit) return const Result.ok(null);
    return _orFail(
      await _trips.finish(
        tripId,
        reason: elsewhere?.reason,
        metersFromDestination: elsewhere?.meters,
      ),
      'No se pudo terminar el viaje.',
    );
  }

  Future<Result<void>> _cancel(String reason) async {
    if (!canCancel) return const Result.ok(null);
    // Antes de escribir: el cambio de estado puede llegar primero, y saldría
    // como si hubiera cancelado el cliente.
    _cancelledByMe = true;
    final result = await _trips.cancelAsDriver(
      tripId,
      reason: reason,
      penaltyNotified: cancelHasPenalty(reason),
    );
    if (result is Ok) {
      unawaited(_tracking.stop());
    } else {
      _cancelledByMe = false;
    }
    return _orFail(result, 'No se pudo cancelar el viaje.');
  }

  /// Aviso si está cerca de la pausa por cancelar mucho; `null` si no, o si no
  /// se pudo leer (el servidor cuenta igual).
  Future<String?> cancelWarning() => _pauses.cancelWarning(driverId, _now());

  Future<void> _markNoResponse() async {
    if (status != SolicitudEstado.enEspera) return;
    _orFail(
      await _trips.markNoResponse(tripId, waitingSince: trip?.waitingSince),
      'No se pudo marcar sin respuesta.',
    );
  }

  // ── Código ─────────────────────────────────────────────────────────────

  Future<Result<PickupCodeResult>> validateCode(String code) async {
    // "Listo" en el teclado no pasa por el botón: sin esto, se validaba dos
    // veces.
    if (_validating) return const Result.ok(PickupCodeResult.inProgress);
    _validating = true;
    _notify();
    final result = await _trips.startRide(tripId, code);
    _validating = false;
    if (result case Ok(value: PickupCodeResult.correct)) wait.close();
    _notify();
    return result;
  }

  /// Con el código ya validado no vuelve la espera, aunque el viaje todavía
  /// diga `en camino`: taparía el aviso de que van al destino.
  void codeClosed({required bool validated}) => wait.closeCode(
    stillWaiting:
        !validated &&
        (status == SolicitudEstado.enEspera ||
            status == SolicitudEstado.enCamino),
  );

  // ── Segundo plano ──────────────────────────────────────────────────────

  /// El GPS sigue con la pantalla bloqueada hasta terminar el viaje: mueve el
  /// mapa del cliente en la recogida y la barra de su pantalla bloqueada en ruta.
  void onPaused() => _inBackground = true;

  Future<void> onResumed() async {
    _inBackground = false;
    // Con la app dormida la cuenta atrás se detiene.
    if (status == SolicitudEstado.enEspera) wait.sync(trip?.waitingSince);
    _notify();
    if (!canCancel) return;
    // El sistema pudo haberlo cerrado para ahorrar memoria.
    // Al encenderse ya envía el punto de esta apertura.
    if (_tracking.active) {
      await _tracking.sendCurrent();
    } else {
      await _tracking.start(onBoard: onBoard);
    }
    if (_disposed) return;
    await _traceRoute();
  }

  Result<void> _orFail(Result<void> result, String message) {
    if (result case Error(:final error)) _fail('$message $error');
    return result;
  }

  void _fail(String message) {
    _error = message;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tripSub?.cancel();
    _profileSub?.cancel();
    _positionSub?.cancel();
    reportArrival.removeListener(_notify);
    finish.removeListener(_notify);
    cancel.removeListener(_notify);
    extendWait.removeListener(_notify);
    wait.dispose();
    chat.dispose();
    unawaited(_tracking.stop());
    _alerts.screenClosed(tripId);
    // Que no se acumulen los avisos de un viaje que ya terminó.
    if (!_keepAlerts) unawaited(_alerts.clearAll());
    super.dispose();
  }
}
