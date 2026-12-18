import 'package:taxi_app/data/services/penalty/penalty_firestore_service.dart';
import 'package:taxi_app/domain/models/penalty.dart';

import 'penalty_repository.dart';

class PenaltyRepositoryFirebase implements PenaltyRepository {
  PenaltyRepositoryFirebase({required PenaltyFirestoreService service})
    : _service = service;

  final PenaltyFirestoreService _service;

  @override
  Stream<bool> watchPending(String uid, {required bool asDriver}) => _service
      .watch(uid)
      .map((data) {
        final debt = data[asDriver ? 'conductor' : 'cliente'];
        // Con `aplicadaEn` ya se está cobrando en otro viaje.
        return debt is Map && debt['aplicadaEn'] == null;
      })
      // Sin poder leerla no se avisa; el valor del viaje igual la muestra.
      .handleError((Object _) {});

  @override
  Future<OnBoardCancel> onBoardCancel(
    String uid, {
    required bool asDriver,
  }) async {
    final role = asDriver ? 'conductor' : 'cliente';
    try {
      final data = await _service.get(uid);
      // Con una deuda abierta el servidor no cuenta otra.
      if (data[role] is Map) return OnBoardCancel.alreadyOwes;
      final strikes = data['avisos'];
      return strikes is Map && strikes[role] == 1
          ? OnBoardCancel.charge
          : OnBoardCancel.warning;
    } catch (_) {
      // Sin saberlo se avisa del cobro: mejor de más que de menos.
      return OnBoardCancel.charge;
    }
  }
}
