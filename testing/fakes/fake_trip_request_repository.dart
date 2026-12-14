import 'package:taxi_app/data/repositories/trip_request/trip_request_repository.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/utils/result.dart';

/// [TripRequestRepository] en memoria: guarda los borradores y responde
/// [outcome].
class FakeTripRequestRepository implements TripRequestRepository {
  FakeTripRequestRepository({Result<CreateTripOutcome>? outcome})
    : outcome = outcome ?? const Result.ok(TripCreated('s1'));

  Result<CreateTripOutcome> outcome;
  final drafts = <TripDraft>[];

  @override
  Future<Result<CreateTripOutcome>> create(TripDraft draft) async {
    drafts.add(draft);
    return outcome;
  }
}
