import 'dart:async';

import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [TripRepository] en memoria: se le dicta lo que llega y anota lo escrito.
class FakeTripRepository implements TripRepository {
  final _trips = StreamController<Trip>.broadcast();
  final _codes = StreamController<PickupCode?>.broadcast();

  /// Es broadcast: lo emitido antes de que alguien escuche se pierde.
  void emit(Trip trip) => _trips.add(trip);
  void emitError(Object error) => _trips.addError(error);
  void emitCode(PickupCode? code) => _codes.add(code);

  /// `true` = toda acción falla.
  bool fail = false;

  /// Código que tiene el viaje.
  String? code;

  /// Estados escritos, en orden.
  final statuses = <String>[];
  final extensions = <String>[];
  final payments = <String>[];
  final cancellations = <({String by, String? reason})>[];

  /// La última cancelación iba avisada de la penalización.
  bool? penaltyNotified;
  final driverChanges = <(String before, String after)>[];

  Future<Result<T>> _run<T>(T Function() action) async => fail
      ? const Result.error(AppException('Revisa tu conexión.'))
      : Result.ok(action());

  /// Lo que hay guardado, por id, y el viaje sin terminar del usuario.
  final stored = <String, Trip>{};
  Trip? active;

  @override
  Future<Result<Trip?>> find(String tripId) => _run(() => stored[tripId]);

  @override
  Future<Result<Trip?>> findActive(String userId, {required bool asDriver}) =>
      _run(() => active);

  /// Viajes completados; con [fail] la lectura falla.
  TripHistory history = const TripHistory([], isComplete: true);

  /// Desde cuándo se pidió el historial, cada vez.
  final historyRequests = <DateTime?>[];

  @override
  Stream<TripHistory> watchHistory(
    String userId, {
    required bool asDriver,
    DateTime? since,
  }) {
    historyRequests.add(since);
    return fail ? Stream.error(Exception('sin red')) : Stream.value(history);
  }

  List<LiveTrip> live = [];

  @override
  Future<Result<List<LiveTrip>>> findLive() => _run(() => live);

  int completed = 0;
  String? unrated;
  final ratings = <({double stars, String comment, bool asDriver})>[];

  @override
  Future<Result<String?>> findUnrated(
    String userId, {
    required bool asDriver,
  }) => _run(() => unrated);

  @override
  Future<Result<void>> rate(
    String tripId,
    TripRating rating, {
    required bool asDriver,
  }) => _run(
    () => ratings.add((
      stars: rating.stars,
      comment: rating.comment,
      asDriver: asDriver,
    )),
  );

  @override
  Future<Result<int>> countCompleted(String userId, {required bool asDriver}) =>
      _run(() => completed);

  @override
  Stream<Trip> watch(String tripId) => _trips.stream;

  @override
  Stream<PickupCode?> watchPickupCode(String tripId) => _codes.stream;

  @override
  Future<Result<void>> updateDriver(
    String tripId, {
    required DriverProfile before,
    required DriverProfile after,
  }) => _run(() => driverChanges.add((before.name, after.name)));

  @override
  Future<Result<void>> confirmOnMyWay(String tripId) =>
      _run(() => statuses.add(SolicitudEstado.enCamino));

  @override
  Future<Result<void>> cancelAsClient(
    String tripId, {
    String? reason,
    bool penaltyNotified = false,
  }) => _run(() {
    cancellations.add((by: 'cliente', reason: reason));
    this.penaltyNotified = penaltyNotified;
  });

  @override
  Future<Result<void>> reportArrival(String tripId) =>
      _run(() => statuses.add(SolicitudEstado.enEspera));

  @override
  Future<Result<PickupCodeResult>> startRide(String tripId, String code) =>
      _run(() {
        if (this.code == null) return PickupCodeResult.notGenerated;
        if (this.code != code) return PickupCodeResult.incorrect;
        statuses.add(SolicitudEstado.enRuta);
        return PickupCodeResult.correct;
      });

  @override
  Future<Result<void>> finish(
    String tripId, {
    String? reason,
    double? metersFromDestination,
  }) => _run(() {
    statuses.add(SolicitudEstado.completado);
    finishedElsewhere = (reason: reason, meters: metersFromDestination);
  });

  /// Con qué se terminó el último viaje.
  ({String? reason, double? meters})? finishedElsewhere;

  @override
  Future<Result<void>> markNoResponse(
    String tripId, {
    DateTime? waitingSince,
  }) => _run(() => statuses.add(SolicitudEstado.sinRespuesta));

  @override
  Future<Result<void>> extendWait(String tripId, {required bool asClient}) =>
      _run(() => extensions.add(asClient ? 'cliente' : 'conductor'));

  @override
  Future<Result<void>> setPaymentMethod(String tripId, String method) =>
      _run(() => payments.add(method));

  @override
  Future<Result<void>> cancelAsDriver(
    String tripId, {
    required String reason,
    bool penaltyNotified = false,
  }) => _run(() {
    cancellations.add((by: 'conductor', reason: reason));
    this.penaltyNotified = penaltyNotified;
  });
}
