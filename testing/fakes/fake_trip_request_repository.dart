import 'dart:async';

import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/result.dart';

/// [TripRequestRepository] en memoria: anota cada llamada en [calls],
/// responde [outcome] al crear y [writeResult] al escribir. [emit] manda un
/// estado nuevo de la solicitud a quien la esté siguiendo.
class FakeTripRequestRepository implements TripRequestRepository {
  FakeTripRequestRepository({Result<CreateTripOutcome>? outcome})
    : outcome = outcome ?? const Result.ok(TripCreated('s1'));

  Result<CreateTripOutcome> outcome;
  Result<void> writeResult = const Result.ok(null);
  Result<String?> inactivityResult = const Result.ok(null);
  final drafts = <TripDraft>[];
  final calls = <String>[];
  final _search = StreamController<TripSearch?>.broadcast();

  bool get isWatched => _search.hasListener;

  void emit(TripSearch? search) => _search.add(search);

  Future<Result<void>> _write(String call) async {
    calls.add(call);
    return writeResult;
  }

  @override
  Future<Result<CreateTripOutcome>> create(TripDraft draft) async {
    drafts.add(draft);
    return outcome;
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
}
