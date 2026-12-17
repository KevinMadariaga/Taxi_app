import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/admin_inbox/admin_inbox_repository.dart';
import 'package:taxi_app/data/repositories/driver_presence/driver_presence_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/result.dart';

enum MapFilter { all, free, onTrip }

/// Lo que espera al administrador, de lo más a lo menos urgente.
enum PendingKind {
  waitingTrips,
  activations,
  reports,
  messages,
  expiring,
  suggestions,
}

/// Inicio del administrador: quién está conectado ahora y qué requiere su
/// atención.
class AdminHomeViewModel extends ChangeNotifier {
  AdminHomeViewModel({
    required ManagedUserRepository users,
    required DriverPresenceRepository presence,
    required TripRepository trips,
    required AdminInboxRepository inbox,
    DateTime Function()? now,
  }) : _trips = trips,
       _inbox = inbox,
       _now = now ?? DateTime.now {
    _listen(users.watchDrivers(), (value) {
      _users = value;
      _usersLoaded = true;
    });
    _listen(presence.watch(), (value) => _connected = value);
    for (final kind in InboxKind.values) {
      _listen(inbox.watch(kind), (count) => _counts[kind] = count);
    }
    inbox.startAlerts();
    _loadTrips();
  }

  /// Cada cuánto se leen los viajes; tras un fallo se espera más.
  static const _refresh = Duration(seconds: 30);
  static const _retry = Duration(minutes: 2);

  final TripRepository _trips;
  final AdminInboxRepository _inbox;
  final DateTime Function() _now;

  final _subscriptions = <StreamSubscription<void>>[];
  Timer? _timer;
  bool _disposed = false;
  bool _active = true;
  bool _loading = false;

  List<ManagedUser> _users = const [];
  List<ConnectedDriver> _connected = const [];
  List<LiveTrip> _live = const [];
  final _counts = <InboxKind, int>{};

  DateTime get now => _now();

  bool _tripsFailed = false;

  /// No se pudieron leer los viajes: lo que se ve puede estar viejo.
  bool get tripsFailed => _tripsFailed;

  /// Uno que falle no apaga los demás.
  void _listen<T>(Stream<T> stream, ValueChanged<T> onValue) =>
      _subscriptions.add(
        stream.listen(
          (value) {
            onValue(value);
            notifyListeners();
          },
          onError: (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'inicio del admin'),
        ),
      );

  Future<void> _loadTrips() async {
    if (_loading) return;
    _loading = true;
    final result = await _trips.findLive();
    _loading = false;
    if (_disposed) return;
    _tripsFailed = result is Error;
    if (result case Ok(:final value)) {
      _live = value;
      _tripsLoaded = true;
    }
    notifyListeners();
    _timer?.cancel();
    if (_active) _timer = Timer(_tripsFailed ? _retry : _refresh, _loadTrips);
  }

  /// En segundo plano no se gasta en leer viajes que nadie está mirando.
  set isActive(bool value) {
    if (_active == value) return;
    _active = value;
    if (value) {
      unawaited(_loadTrips());
    } else {
      _timer?.cancel();
    }
  }

  // ── Mapa ──────────────────────────────────────────────────────────────

  MapFilter _filter = MapFilter.all;
  MapFilter get filter => _filter;

  void setFilter(MapFilter value) {
    _filter = value;
    notifyListeners();
  }

  List<LiveTrip> get _onTrip => [
    for (final trip in _live)
      if (!trip.isSearching) trip,
  ];

  /// Conectados sin viaje. El que acaba de aceptar sigue un momento en los
  /// dos lados.
  List<ConnectedDriver> get _free {
    final busy = {for (final trip in _onTrip) trip.trip.driver.id};
    return [
      for (final driver in _connected)
        if (!busy.contains(driver.id)) driver,
    ];
  }

  int get freeCount => _free.length;
  int get onTripCount => _onTrip.length;

  List<ConnectedDriver> get visibleDrivers =>
      _filter == MapFilter.onTrip ? const [] : _free;

  List<LiveTrip> get visibleTrips =>
      _filter == MapFilter.free ? const [] : _onTrip;

  /// Los que nadie ha aceptado, del que más lleva esperando al que menos. Se
  /// ven con cualquier filtro.
  List<LiveTrip> get waitingTrips => [
    for (final trip in _live)
      if (trip.isWaitingTooLong(now)) trip,
  ]..sort((a, b) => a.requestedAt!.compareTo(b.requestedAt!));

  // ── Pendientes ────────────────────────────────────────────────────────

  /// Los pedidos más recientes primero.
  List<ManagedUser> get activations =>
      [
        for (final user in _users)
          if (user.isDriver && user.statusAt(now) == DriverStatus.pending) user,
      ]..sort(
        (a, b) => newestFirst(a.activationRequestedAt, b.activationRequestedAt),
      );

  /// La que vence antes, primero.
  List<ManagedUser> get expiring =>
      [
        for (final user in _users)
          if (user.isExpiringAt(now) && !user.isDisabled) user,
      ]..sort(
        (a, b) => a.profile.driver.membershipExpiresAt!.compareTo(
          b.profile.driver.membershipExpiresAt!,
        ),
      );

  int get messages => _counts[InboxKind.messages] ?? 0;

  int countOf(PendingKind kind) => switch (kind) {
    PendingKind.waitingTrips => waitingTrips.length,
    PendingKind.activations => activations.length,
    PendingKind.reports => _counts[InboxKind.reports] ?? 0,
    PendingKind.messages => messages,
    PendingKind.expiring => expiring.length,
    PendingKind.suggestions => _counts[InboxKind.suggestions] ?? 0,
  };

  bool _usersLoaded = false;
  bool _tripsLoaded = false;

  /// Falta algo por llegar: no se puede decir que no hay pendientes.
  bool get isLoading =>
      !_usersLoaded ||
      !_tripsLoaded ||
      _counts.length < InboxKind.values.length;

  List<PendingKind> get pending => [
    for (final kind in PendingKind.values)
      if (countOf(kind) > 0) kind,
  ];

  int get pendingCount => pending.fold(0, (sum, kind) => sum + countOf(kind));

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _inbox.stopAlerts();
    super.dispose();
  }
}
