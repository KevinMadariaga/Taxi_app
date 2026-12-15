import 'package:taxi_app/data/services/penalty/penalty_firestore_service.dart';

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
}
