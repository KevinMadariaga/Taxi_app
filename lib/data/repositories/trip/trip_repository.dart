import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/utils/result.dart';

/// El viaje en curso, de `asignado` a `completado`, del lado del cliente y del
/// conductor. Antes de eso la solicitud es de `TripRequestRepository`.
///
/// Los errores de las acciones traen un mensaje para mostrar (`AppException`).
abstract class TripRepository {
  /// Emite `TripUnavailableException` si la solicitud ya no se puede leer.
  Stream<Trip> watch(String tripId);

  /// `null` mientras el conductor no reporte su llegada.
  Stream<PickupCode?> watchPickupCode(String tripId);

  /// El conductor cambió su perfil a mitad del viaje: copia los cambios a
  /// la solicitud, lo único que el cliente puede leer del conductor.
  Future<Result<void>> updateDriver(
    String tripId, {
    required DriverProfile before,
    required DriverProfile after,
  });

  // ── Cliente ────────────────────────────────────────────────────────────

  /// "Voy en camino" al vehículo.
  Future<Result<void>> confirmOnMyWay(String tripId);

  Future<Result<void>> cancelAsClient(String tripId);

  // ── Conductor ──────────────────────────────────────────────────────────

  /// Llegó al punto: crea el código del cliente y empieza la espera.
  Future<Result<void>> reportArrival(String tripId);

  /// Con el código correcto empieza el tramo al destino.
  Future<Result<PickupCodeResult>> startRide(String tripId, String code);

  Future<Result<void>> finish(String tripId);

  /// Se acabó la espera. No hace nada si el cliente alcanzó a confirmar.
  Future<Result<void>> markNoResponse(String tripId);

  Future<Result<void>> cancelAsDriver(String tripId, {required String reason});
}
