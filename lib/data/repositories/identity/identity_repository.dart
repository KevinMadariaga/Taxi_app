import 'dart:typed_data';

import 'package:taxi_app/domain/models/identity_review.dart';
import 'package:taxi_app/utils/result.dart';

/// Validación de identidad (spec 002): lo que hace el conductor (autorizar,
/// enviar, retirar) y lo que hace el administrador (revisar, decidir,
/// desbloquear). El estado del conductor se lee en `DriverStatusRepository`.
abstract class IdentityRepository {
  /// [version]: la del texto de la autorización que leyó (RF-8).
  Future<Result<void>> consent(String version);

  /// Sube las 3 [captures] (JPEG, menos de 5 MB) y deja el envío "En
  /// revisión". Si falla, nada cuenta como intento y se puede repetir (RF-14).
  Future<Result<void>> submit({
    required String uid,
    required List<Uint8List> captures,
  });

  Future<Result<void>> withdraw();

  /// Envíos en revisión, de la más antigua a la más reciente.
  Stream<List<IdentityReview>> watchPending();

  /// Decisiones sobre [driverId], de la más reciente a la más vieja.
  Stream<List<IdentityDecision>> watchDecisions(String driverId);

  /// URLs de la copia de la foto propuesta y de las 3 capturas de [review].
  Future<Result<ReviewPhotoUrls>> photoUrls(IdentityReview review);

  Future<Result<void>> approve({
    required String driverId,
    required String submissionId,
  });

  /// Exige [reason]. [byPhotos] gasta un intento; por los datos, no.
  Future<Result<void>> reject({
    required String driverId,
    required String submissionId,
    required bool byPhotos,
    required String reason,
  });

  Future<Result<void>> unlock(String driverId);
}
