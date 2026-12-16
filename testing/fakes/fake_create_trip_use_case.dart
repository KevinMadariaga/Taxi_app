import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/use_cases/create_trip_use_case.dart';
import 'package:taxi_app/utils/result.dart';

/// [CreateTripUseCase] que anota lo pedido y responde [outcome].
class FakeCreateTripUseCase implements CreateTripUseCase {
  Result<CreateTripOutcome> outcome = const Result.ok(TripCreated('s1'));
  final drafts = <TripDraft>[];

  @override
  Future<Result<CreateTripOutcome>> call(TripDraft draft) async {
    drafts.add(draft);
    return outcome;
  }
}
