import 'dart:typed_data';

import 'package:taxi_app/utils/app_exception.dart';

import 'driver_status.dart';

/// Estado de una tarjeta de propiedad (004, `tarjetas.{tipo}.estado`).
enum CardState { none, inReview, approved, rejected }

/// Tarjeta de propiedad de un vehículo (`conductores_estado/{uid}.tarjetas.{tipo}`).
/// La escribe solo el servidor.
class VehicleCard {
  const VehicleCard({
    required this.type,
    this.plate = '',
    this.state = CardState.none,
    this.rejection,
    this.submittedAt,
    this.submissionId,
    this.frontPath,
    this.backPath,
    this.withRegistration = false,
    this.decidedAt,
    this.vehicleChanged = false,
  });

  /// `carro` o `moto`.
  final String type;

  /// La enviada; si está aprobada, la aprobada.
  final String plate;
  final CardState state;

  /// Solo el motivo y cuándo (`byPhotos` siempre `false`).
  final IdentityRejection? rejection;
  final DateTime? submittedAt;

  /// El `envioId`: lo manda la revisión como `tarjetaVista` (D-19) y lo
  /// reutiliza "Ser conductor" (D-23).
  final String? submissionId;

  /// Rutas en Storage; `null` después de borrarlas.
  final String? frontPath;
  final String? backPath;

  /// Va con un registro de conductor (`conRegistro`).
  final bool withRegistration;

  /// Cuándo se aprobó o rechazó.
  final DateTime? decidedAt;

  /// Ya estaba aprobada y volvió a revisión porque cambió la foto o el modelo
  /// del vehículo (`cambioVehiculo`).
  final bool vehicleChanged;

  /// En revisión sin registro: sale sola en la lista del administrador.
  bool get isLoose => state == CardState.inReview && !withRegistration;
}

/// Frente y reverso tomados con la cámara (JPEG, menos de 5 MB cada una).
class CardPhotos {
  const CardPhotos({required this.front, required this.back});

  final Uint8List front;
  final Uint8List back;
}

/// Las fotos tomadas no sirven: reintentar con las mismas fallaría igual.
class CardPhotosRejectedException extends AppException {
  const CardPhotosRejectedException(super.message);
}

/// La tarjeta que "Ser conductor" iba a reutilizar ya no vale (rechazada u
/// otra placa): hay que tomar las fotos de nuevo (respuesta 25).
class CardChangedException extends AppException {
  const CardChangedException()
    : super('Tu tarjeta de propiedad cambió. Toma las fotos de nuevo.');
}
