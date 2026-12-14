import 'package:taxi_app/domain/models/create_trip_outcome.dart';
import 'package:taxi_app/domain/models/trip_draft.dart';
import 'package:taxi_app/utils/result.dart';

/// Solicitudes de viaje del cliente con sesión iniciada.
abstract class TripRequestRepository {
  /// Crea la solicitud. El error trae un mensaje para mostrar
  /// (`AppException`).
  Future<Result<CreateTripOutcome>> create(TripDraft draft);
}
