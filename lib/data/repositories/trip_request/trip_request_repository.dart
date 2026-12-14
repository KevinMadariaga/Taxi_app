import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/result.dart';

/// Solicitudes de viaje del cliente con sesión iniciada. Los errores traen
/// un mensaje para mostrar (`AppException`).
abstract class TripRequestRepository {
  Future<Result<CreateTripOutcome>> create(TripDraft draft);

  /// La solicitud en vivo; `null` si el documento ya no existe.
  Stream<TripSearch?> watch(String requestId);

  Future<Result<void>> changeVehicle(String requestId, VehicleType vehicle);

  /// Nueva oferta del cliente; descarta las contraofertas pendientes. Falla
  /// si la solicitud ya no está buscando.
  Future<Result<void>> changeFare(String requestId, double fare);

  /// Acepta la contraoferta de [driverId]: el viaje queda asignado.
  Future<Result<void>> acceptOffer(String requestId, String driverId);

  Future<Result<void>> rejectOffer(String requestId, String driverId);

  Future<Result<void>> cancel(String requestId);

  /// `Ok(null)` si la canceló; `Ok(estado)` si no, porque ya había salido de
  /// `buscando` (p. ej. un conductor aceptó un instante antes).
  Future<Result<String?>> cancelForInactivity(String requestId);

  /// "Avísame cuando haya un conductor".
  Future<Result<void>> enableNotify(String requestId);
}
