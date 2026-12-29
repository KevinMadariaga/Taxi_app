import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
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

/// Historial de viajes del cliente y del conductor, por fecha. El conductor
/// además ve el resumen de lo que está mirando.
class TripHistoryViewModel extends CompletedTripsViewModel {
  TripHistoryViewModel({
    required super.auth,
    required super.trips,
    required super.asDriver,
    super.userId,
    required LocationRepository location,
    DateTime Function()? now,
  }) : _location = location,
       _isOwn = userId == null,
       _now = now ?? DateTime.now;

  final LocationRepository _location;
  final DateTime Function() _now;

  /// `false` cuando lo mira el administrador.
  final bool _isOwn;

  /// Solo hoy por defecto: verlos todos se confundía con las ganancias.
  late HistoryRange _range = _isOwn ? HistoryRange.today : HistoryRange.all;
  HistoryRange get range => _range;

  void setRange(HistoryRange value) {
    _range = value;
    if (value == HistoryRange.all && isBounded) return loadAll();
    notifyListeners();
  }

  /// Abre en "Hoy": basta la semana, y ayer si hoy es lunes.
  @override
  DateTime? get since {
    if (!_isOwn) return null;
    final today = dateOnly(colombiaTime(_now()));
    final back = today.weekday == DateTime.monday ? 1 : today.weekday - 1;
    return fromColombiaTime(
      DateTime(today.year, today.month, today.day - back),
    );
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
}
