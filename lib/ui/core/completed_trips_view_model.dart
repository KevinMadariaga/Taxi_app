import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';

/// Base de las pantallas que leen los viajes completados: historial, ganancias
/// y comentarios.
abstract class CompletedTripsViewModel extends ChangeNotifier {
  CompletedTripsViewModel({
    required AuthRepository auth,
    required TripRepository trips,
    required this.asDriver,
    String? userId,
  }) : userId = userId ?? auth.currentUserId ?? '',
       _repository = trips {
    _listen();
  }

  final TripRepository _repository;

  /// De quién son los viajes: quien tiene la sesión, o el conductor que mira el
  /// administrador.
  final String userId;
  final bool asDriver;

  StreamSubscription<TripHistory>? _subscription;

  List<Trip>? _trips;

  /// `null` hasta que carga.
  List<Trip>? get trips => _trips;

  bool _isPartial = false;

  /// El servidor no los ha confirmado: los que hay en el teléfono pueden ser
  /// solo unos cuantos, y los totales saldrían de menos.
  bool get isPartial => _isPartial;

  bool _failed = false;
  bool get failed => _failed;

  /// Desde cuándo basta para abrir la pantalla; `null`, todos.
  @protected
  DateTime? get since => null;

  bool _loadsAll = false;

  /// Solo se pidió una parte: que no haya ninguno no significa que nunca haya
  /// hecho un viaje.
  bool get isBounded => !_loadsAll && since != null;

  /// Quita los que están: su resumen pasaría por el de todos.
  void loadAll() {
    if (!isBounded) return;
    _loadsAll = true;
    _trips = null;
    retry();
  }

  void _listen() {
    if (userId.isEmpty) {
      _failed = true;
      return;
    }
    _subscription = _repository
        .watchHistory(
          userId,
          asDriver: asDriver,
          since: _loadsAll ? null : since,
        )
        .listen(
          _onHistory,
          onError: (Object e, StackTrace st) {
            ErrorReporter.report(e, st, reason: 'viajes completados');
            _onFailed();
          },
        );
  }

  void _onHistory(TripHistory history) {
    // Sin red y sin copia en el teléfono: decir que no tiene viajes sería
    // falso.
    if (history.trips.isEmpty && !history.isComplete) return _onFailed();
    _trips = includesCancelledOnRoute
        ? history.trips
        : [
            for (final trip in history.trips)
              if (!trip.cancelledOnRoute) trip,
          ];
    _isPartial = !history.isComplete;
    _failed = false;
    notifyListeners();
  }

  void _onFailed() {
    // Con los viajes ya a la vista, perder la conexión no los quita.
    if (_trips != null) return;
    _failed = true;
    notifyListeners();
  }

  /// Solo el historial muestra los cancelados en ruta; ganancias y
  /// comentarios cuentan los completados.
  @protected
  bool get includesCancelledOnRoute => false;

  void retry() {
    _subscription?.cancel();
    _failed = false;
    _listen();
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}

/// Promedio de estrellas de los viajes que las tienen, y cuántos son.
({double average, int count}) averageStars(Iterable<Trip> trips) {
  final stars = [
    for (final trip in trips)
      if (trip.ratingByClient case final rating? when rating.stars > 0)
        rating.stars,
  ];
  return (
    average: stars.isEmpty ? 0 : stars.reduce((a, b) => a + b) / stars.length,
    count: stars.length,
  );
}
