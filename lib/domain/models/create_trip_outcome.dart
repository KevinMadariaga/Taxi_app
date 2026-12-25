import 'package:taxi_app/domain/models/driver_status.dart';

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

/// Con la exigencia encendida y la identidad sin validar: no se creó nada y lo
/// elegido se conserva (004 RF-7).
final class TripNeedsIdentity extends CreateTripOutcome {
  const TripNeedsIdentity(this.state);
  final IdentityState state;
}
