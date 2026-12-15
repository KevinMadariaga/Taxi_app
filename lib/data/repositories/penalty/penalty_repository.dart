/// Penalizaciones por cancelar con el pasajero a bordo.
abstract class PenaltyRepository {
  /// `true` si el siguiente viaje de [uid] la va a cobrar. Cada rol tiene la
  /// suya: una misma cuenta puede ser cliente y conductor.
  Stream<bool> watchPending(String uid, {required bool asDriver});
}
