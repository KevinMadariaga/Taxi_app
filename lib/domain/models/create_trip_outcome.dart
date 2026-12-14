/// Resultado de pedir un viaje (los fallos van como `Result.error`).
sealed class CreateTripOutcome {
  const CreateTripOutcome();
}

/// Se creó la solicitud.
final class TripCreated extends CreateTripOutcome {
  const TripCreated(this.requestId);
  final String requestId;
}

/// El cliente ya tenía una solicitud activa: no se creó otra.
final class TripAlreadyActive extends CreateTripOutcome {
  const TripAlreadyActive(this.requestId);
  final String requestId;
}
