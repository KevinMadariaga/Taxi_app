import 'dart:async';

import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/utils/colombia_time.dart';

enum HistoryRange {
  today('Hoy'),
  yesterday('Ayer'),
  week('Esta semana'),
  all('Todos');

  const HistoryRange(this.label);

  final String label;
}

/// Historial de viajes del cliente y del conductor. El conductor además filtra
/// por fecha y ve el resumen de lo que está mirando.
class TripHistoryViewModel extends CompletedTripsViewModel {
  TripHistoryViewModel({
    required super.auth,
    required super.trips,
    required super.asDriver,
    super.userId,
    required UserRepository users,
    required LocationRepository location,
    DateTime Function()? now,
  }) : _users = users,
       _location = location,
       _isOwn = userId == null,
       _now = now ?? DateTime.now;

  final UserRepository _users;
  final LocationRepository _location;
  final DateTime Function() _now;

  /// `false` cuando lo mira el administrador.
  final bool _isOwn;

  /// Solo hoy por defecto: verlos todos se confundía con las ganancias.
  late HistoryRange _range = asDriver && _isOwn
      ? HistoryRange.today
      : HistoryRange.all;
  HistoryRange get range => _range;

  void setRange(HistoryRange value) {
    _range = value;
    notifyListeners();
  }

  List<Trip> get visibleTrips => [
    for (final trip in trips ?? const <Trip>[])
      if (_inRange(trip.finishedAt)) trip,
  ];

  /// Un viaje sin fecha solo sale en "Todos".
  bool _inRange(DateTime? finishedAt) {
    if (_range == HistoryRange.all) return true;
    if (finishedAt == null) return false;
    final day = dateOnly(colombiaTime(finishedAt));
    final today = dateOnly(colombiaTime(_now()));
    return switch (_range) {
      HistoryRange.today => day == today,
      HistoryRange.yesterday =>
        day == DateTime(today.year, today.month, today.day - 1),
      _ =>
        !day.isAfter(today) &&
            !day.isBefore(
              DateTime(today.year, today.month, today.day - today.weekday + 1),
            ),
    };
  }

  final _destinations = <String, Future<String>>{};

  /// La dirección guardada; si el viaje es viejo y solo trae el punto, se
  /// busca una vez.
  Future<String> destinationOf(Trip trip) =>
      _destinations.putIfAbsent(trip.id, () async {
        final point = trip.destination;
        final found = point == null ? '' : await _location.addressFor(point);
        return found.isEmpty ? 'Destino no disponible' : found;
      });

  @override
  bool get includesCancelledOnRoute => true;

  bool _ratingSaved = false;

  @override
  void onHistory(TripHistory history) {
    // Una vez por pantalla, y solo con todos los viajes: con los que tenga el
    // teléfono sin red quedaría un promedio falso en su perfil.
    if (!asDriver || !_isOwn || _ratingSaved || !history.isComplete) return;
    _ratingSaved = true;
    final rating = averageStars(history.trips);
    if (rating.count == 0) return;
    unawaited(
      _users.saveDriverRating(
        userId,
        average: double.parse(rating.average.toStringAsFixed(2)),
        count: rating.count,
      ),
    );
  }
}
