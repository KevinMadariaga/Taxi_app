import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/live_trip.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/utils/result.dart';

/// El viaje en curso, de `asignado` a `completado`, del lado del cliente y del
/// conductor. Antes de eso la solicitud es de `TripRequestRepository`.
///
/// Los errores de las acciones traen un mensaje para mostrar (`AppException`).
abstract class TripRepository {
  /// Emite `TripUnavailableException` si la solicitud ya no se puede leer.
  Stream<Trip> watch(String tripId);

  /// Una sola lectura; `null` si ya no existe.
  Future<Result<Trip?>> find(String tripId);

  /// Su viaje sin terminar, o `null`.
  Future<Result<Trip?>> findActive(String userId, {required bool asDriver});

  /// `null` mientras el conductor no reporte su llegada.
  Stream<PickupCode?> watchPickupCode(String tripId);

  /// El conductor cambió su perfil a mitad del viaje: copia los cambios a
  /// la solicitud, lo único que el cliente puede leer del conductor.
  Future<Result<void>> updateDriver(
    String tripId, {
    required DriverProfile before,
    required DriverProfile after,
  });

  /// Dar más tiempo: la espera vuelve a 3:00 en los dos teléfonos. El cliente
  /// solo puede una vez por viaje. No hace nada si la espera ya terminó.
  Future<Result<void>> extendWait(String tripId, {required bool asClient});

  /// Los viajes que ha completado y los cancelados con el pasajero a bordo
  /// (`canceladaEnRuta`), en vivo. Cada viaje es una lectura que se cobra:
  /// [since] trae solo los terminados desde ahí.
  Stream<TripHistory> watchHistory(
    String userId, {
    required bool asDriver,
    DateTime? since,
  });

  /// Cuántos viajes ha completado como cliente o como conductor.
  Future<Result<int>> countCompleted(String userId, {required bool asDriver});

  /// Todos los que buscan conductor o están en curso. Solo para el
  /// administrador: las reglas rechazan a los demás.
  Future<Result<List<LiveTrip>>> findLive();

  /// Califica el viaje ya completado: el cliente al conductor, o al revés. El
  /// conductor solo puede una vez.
  Future<Result<void>> rate(
    String tripId,
    TripRating rating, {
    required bool asDriver,
  });

  // ── Cliente ────────────────────────────────────────────────────────────

  /// "Voy en camino" al vehículo.
  Future<Result<void>> confirmOnMyWay(String tripId);

  /// [penaltyNotified]: se le avisó de la penalización y aun así canceló.
  Future<Result<void>> cancelAsClient(
    String tripId, {
    String? reason,
    bool penaltyNotified,
  });

  Future<Result<void>> setPaymentMethod(String tripId, String method);

  /// Id de su último viaje completado sin calificar, o `null`.
  /// Al conductor solo se le mira el último.
  Future<Result<String?>> findUnrated(String userId, {required bool asDriver});

  // ── Conductor ──────────────────────────────────────────────────────────

  /// Llegó al punto: crea el código del cliente y empieza la espera.
  Future<Result<void>> reportArrival(String tripId);

  /// Con el código correcto empieza el tramo al destino.
  Future<Result<PickupCodeResult>> startRide(String tripId, String code);

  /// [reason] y [metersFromDestination]: si lo terminó lejos del destino.
  Future<Result<void>> finish(
    String tripId, {
    String? reason,
    double? metersFromDestination,
  });

  /// Se acabó la espera que empezó en [waitingSince]. No hace nada si el
  /// cliente alcanzó a confirmar o si se dio más tiempo.
  Future<Result<void>> markNoResponse(String tripId, {DateTime? waitingSince});

  Future<Result<void>> cancelAsDriver(
    String tripId, {
    required String reason,
    bool penaltyNotified,
  });
}
