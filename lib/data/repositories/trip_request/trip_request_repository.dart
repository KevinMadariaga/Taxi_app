import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/domain/models/trip_client.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/utils/result.dart';

/// Solicitudes de viaje, del lado del cliente y del conductor. Los errores traen
/// un mensaje para mostrar (`AppException`).
abstract class TripRequestRepository {
  /// Con la exigencia de identidad encendida y sin validar, no crea nada y el
  /// error es `IdentityRequiredException` con el estado (004 RF-4, RF-8).
  Future<Result<String>> create(TripDraft draft, {required TripClient client});

  /// Id del viaje en curso de [clientId], o del que tiene programado;
  /// `null` si no hay. Sin conexión es `Error`, nunca `null`. [onTripOnly]:
  /// solo con conductor, sin contar la búsqueda abierta.
  Future<Result<String?>> findActive(
    String clientId, {
    bool scheduled = false,
    bool onTripOnly = false,
  });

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

  /// Viajes del cliente que siguen andando mientras él está en el inicio, el
  /// más próximo primero.
  Stream<List<PendingTrip>> watchPending(String clientId);

  /// Cancela uno de [watchPending]. Falla si un conductor acaba de aceptarlo.
  Future<Result<void>> cancelPending(String requestId);

  // ── Conductor ──────────────────────────────────────────────────────────

  /// Todas las que buscan conductor (sin filtrar por distancia).
  Stream<List<OpenTripRequest>> watchOpen(String driverId);

  /// Id del viaje activo asignado al conductor, o `null`.
  Stream<String?> watchAssigned(String driverId);

  /// Si la solicitud abierta sigue disponible. No emite error: si se corta la
  /// lectura es que ya no lo está.
  Stream<RequestAvailability> watchAvailability(
    String requestId,
    String driverId,
  );

  /// El conductor toma el viaje al valor que vio ([seenFare]). Lo decide el
  /// servidor; los rechazos son los de `driver_request_exceptions.dart`
  /// (saldo, valor cambiado, ya tomada, membresía, sin habilitar).
  Future<Result<void>> acceptAsDriver(
    String requestId, {
    required double? seenFare,
    Coordinates? position,
  });

  /// Mismos rechazos que [acceptAsDriver], salvo el del valor.
  Future<Result<void>> sendCounteroffer(
    String requestId, {
    required double fare,
    Coordinates? position,
  });

  /// Suma una vista para el cliente. Nunca falla: es solo un número.
  Future<void> markSeen(String requestId);

  /// Promedio calculado con los viajes completados del conductor.
  Future<Result<({double average, int count})>> driverRatingFromTrips(
    String driverId,
  );
}
