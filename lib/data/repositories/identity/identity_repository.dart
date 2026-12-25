import 'dart:typed_data';

import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/domain/models/vehicle.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/result.dart';

/// Validación de identidad (specs 002 y 004): lo que hace el cliente o el
/// conductor (autorizar, enviar, retirar), la llave de la exigencia a
/// clientes y lo que hace el administrador (revisar, decidir, desbloquear,
/// registros sin fotos). El estado de la cuenta se lee en
/// `DriverStatusRepository`.
abstract class IdentityRepository {
  /// [version]: la del texto de la autorización que leyó (RF-8).
  Future<Result<void>> consent(String version);

  /// Si se exige identidad validada para pedir (`config/clientes`); sin
  /// documento, `false`.
  Stream<bool> watchClientRequirement();

  /// Administrador: encender o apagar esa exigencia (004 RF-2).
  Future<Result<void>> setClientRequirement(bool on);

  /// Sube las 3 [captures] (JPEG, menos de 5 MB) y deja el envío "En
  /// revisión". Si falla, nada cuenta como intento y se puede repetir (RF-14).
  Future<Result<void>> submit({
    required String uid,
    required List<Uint8List> captures,
  });

  Future<Result<void>> withdraw();

  /// Envíos de fotos, registros sin fotos y tarjetas sueltas, del más antiguo
  /// al más reciente.
  Stream<List<IdentityReview>> watchPending();

  /// Decisiones sobre [driverId], de la más reciente a la más vieja.
  Stream<List<IdentityDecision>> watchDecisions(String driverId);

  /// URLs de la copia de la foto propuesta y de las 3 capturas de [review].
  Future<Result<ReviewPhotoUrls>> photoUrls(IdentityReview review);

  /// Frente y reverso de una tarjeta de propiedad.
  Future<Result<CardPhotoUrls>> cardPhotoUrls(VehicleCard card);

  /// [seenRole]: el rol que mostraba la revisión. [cardSeen]: el
  /// `submissionId` de la tarjeta que mostró; sin él no se aprueba ninguna
  /// tarjeta (004 D-19). Devuelve el rol al decidir y si quedó activado (004
  /// RF-15, RF-16).
  Future<Result<IdentityApproval>> approve({
    required String driverId,
    required String submissionId,
    required AccountRole seenRole,
  });

  /// Exige [reason]. [byPhotos] gasta un intento; por los datos, no.
  Future<Result<void>> reject({
    required String driverId,
    required String submissionId,
    required bool byPhotos,
    required String reason,
  });

  Future<Result<void>> unlock(String driverId);

  /// Registro sin fotos (004 RF-33): aprobar activa como conductor.
  /// [cardSeen]: como en [approve].
  Future<Result<void>> approveRegistration(
    String uid, {
    String? cardSeen,
    Vehicle? vehicleSeen,
  });

  /// Exige [reason]; no gasta intento ni toca la identidad.
  Future<Result<void>> rejectRegistration(
    String uid, {
    Vehicle? vehicleSeen,
    required String reason,
    required RejectedPart part,
  });

  /// `vehicleSeen` es el vehículo que mostró la revisión: si el conductor ya
  /// cambió su foto o su modelo, el servidor no decide.
  ///
  /// Tarjeta suelta [type] (`carro`/`moto`) del envío [submissionId]
  /// (004 RF-38).
  Future<Result<void>> approveCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
  });

  /// Exige [reason]; borra sus fotos y no toca la identidad. Por el vehículo
  /// ([part]), borra también su foto, modelo y color.
  Future<Result<void>> rejectCard({
    Vehicle? vehicleSeen,
    required String uid,
    required String type,
    required String submissionId,
    required String reason,
    required RejectedPart part,
  });
}
