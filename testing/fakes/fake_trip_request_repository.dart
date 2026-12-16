import 'dart:async';

import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/result.dart';

/// [TripRequestRepository] en memoria: anota cada llamada en [calls],
/// responde [createResult] al crear y [writeResult] al escribir. [emit] manda un
/// estado nuevo de la solicitud a quien la esté siguiendo.
class FakeTripRequestRepository implements TripRequestRepository {
  Result<String> createResult = const Result.ok('s1');
  Result<String?> activeResult = const Result.ok(null);
  Result<void> writeResult = const Result.ok(null);
  Result<String?> inactivityResult = const Result.ok(null);
  final drafts = <TripDraft>[];
  final clients = <TripClient>[];
  final calls = <String>[];
  final _search = StreamController<TripSearch?>.broadcast();

  bool get isWatched => _search.hasListener;

  void emit(TripSearch? search) => _search.add(search);

  Future<Result<void>> _write(String call) async {
    calls.add(call);
    return writeResult;
  }

  @override
  Future<Result<String>> create(
    TripDraft draft, {
    required TripClient client,
  }) async {
    drafts.add(draft);
    clients.add(client);
    return createResult;
  }

  @override
  Future<Result<String?>> findActive(
    String clientId, {
    bool scheduled = false,
  }) async {
    calls.add(scheduled ? 'programado' : 'activo');
    return activeResult;
  }

  @override
  Stream<TripSearch?> watch(String requestId) => _search.stream;

  @override
  Future<Result<void>> changeVehicle(String requestId, VehicleType vehicle) =>
      _write('vehiculo:${vehicle.firestoreKey}');

  @override
  Future<Result<void>> changeFare(String requestId, double fare) =>
      _write('valor:${fare.toStringAsFixed(0)}');

  @override
  Future<Result<void>> acceptOffer(String requestId, String driverId) =>
      _write('aceptar:$driverId');

  @override
  Future<Result<void>> rejectOffer(String requestId, String driverId) =>
      _write('rechazar:$driverId');

  @override
  Future<Result<void>> cancel(String requestId) => _write('cancelar');

  @override
  Future<Result<String?>> cancelForInactivity(String requestId) async {
    calls.add('inactividad');
    return inactivityResult;
  }

  @override
  Future<Result<void>> enableNotify(String requestId) => _write('aviso');

  final _pending = StreamController<List<PendingTrip>>.broadcast();

  void emitPending(List<PendingTrip> trips) => _pending.add(trips);

  @override
  Stream<List<PendingTrip>> watchPending(String clientId) => _pending.stream;

  @override
  Future<Result<void>> cancelPending(String requestId) =>
      _write('cancelarPendiente:$requestId');

  // ── Conductor ──
  final _open = StreamController<List<OpenTripRequest>>.broadcast();
  final _assigned = StreamController<String?>.broadcast();
  final _availability = StreamController<RequestAvailability>.broadcast();

  bool get isOpenWatched => _open.hasListener;
  bool get isAvailabilityWatched => _availability.hasListener;

  void emitOpen(List<OpenTripRequest> requests) => _open.add(requests);
  void emitAssigned(String? requestId) => _assigned.add(requestId);
  void emitAvailability(RequestAvailability value) => _availability.add(value);

  /// Posición y conductor con los que se aceptó u ofertó por última vez.
  Coordinates? lastDriverPosition;
  DriverProfile? lastDriver;
  ({double average, int count}) tripRating = (average: 0, count: 0);

  @override
  Stream<List<OpenTripRequest>> watchOpen(String driverId) => _open.stream;

  @override
  Stream<String?> watchAssigned(String driverId) => _assigned.stream;

  @override
  Stream<RequestAvailability> watchAvailability(
    String requestId,
    String driverId,
  ) => _availability.stream;

  @override
  Future<Result<void>> acceptAsDriver(
    String requestId, {
    required DriverProfile driver,
    Coordinates? position,
  }) {
    lastDriver = driver;
    lastDriverPosition = position;
    return _write('conductorAcepta:$requestId');
  }

  @override
  Future<Result<void>> sendCounteroffer(
    String requestId, {
    required double fare,
    required DriverProfile driver,
    Coordinates? position,
  }) {
    lastDriver = driver;
    lastDriverPosition = position;
    return _write('contraoferta:$requestId:${fare.toStringAsFixed(0)}');
  }

  @override
  Future<void> markSeen(String requestId) async =>
      calls.add('visto:$requestId');

  @override
  Future<Result<({double average, int count})>> driverRatingFromTrips(
    String driverId,
  ) async => Result.ok(tripRating);
}
