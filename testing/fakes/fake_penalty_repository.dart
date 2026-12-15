import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';

/// [PenaltyRepository] con una respuesta fija.
class FakePenaltyRepository implements PenaltyRepository {
  FakePenaltyRepository({this.pending = false});

  final bool pending;
  final asked = <(String uid, bool asDriver)>[];

  @override
  Stream<bool> watchPending(String uid, {required bool asDriver}) {
    asked.add((uid, asDriver));
    return Stream.value(pending);
  }
}
