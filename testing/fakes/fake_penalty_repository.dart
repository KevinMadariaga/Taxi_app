import 'package:taxi_app/data/repositories/penalty/penalty_repository.dart';
import 'package:taxi_app/domain/models/penalty.dart';

/// [PenaltyRepository] con una respuesta fija.
class FakePenaltyRepository implements PenaltyRepository {
  FakePenaltyRepository({
    this.pending = false,
    this.cancel = OnBoardCancel.warning,
  });

  final bool pending;
  final OnBoardCancel cancel;
  final asked = <(String uid, bool asDriver)>[];

  @override
  Stream<bool> watchPending(String uid, {required bool asDriver}) {
    asked.add((uid, asDriver));
    return Stream.value(pending);
  }

  @override
  Future<OnBoardCancel> onBoardCancel(
    String uid, {
    required bool asDriver,
  }) async => cancel;
}
