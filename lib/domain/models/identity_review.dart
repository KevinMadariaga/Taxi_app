import 'driver_status.dart';

/// Envío "En revisión" de un conductor, como lo ve el administrador
/// (`conductores_estado/{uid}` con `identidad == 'en_revision'`). Nombre,
/// vehículo y placa están en el perfil del conductor (`usuarios/{uid}`).
class IdentityReview {
  const IdentityReview({
    required this.driverId,
    required this.submission,
    this.status = DriverStatus.empty,
  });

  /// `null` si [status] no tiene un envío en revisión.
  static IdentityReview? of(String driverId, DriverStatus status) =>
      switch (status.submission) {
        final submission? when status.identity == IdentityState.inReview =>
          IdentityReview(
            driverId: driverId,
            submission: submission,
            status: status,
          ),
        _ => null,
      };

  final String driverId;
  final IdentitySubmission submission;

  /// Intentos, último rechazo y foto ya aprobada.
  final DriverStatus status;
}

/// Enlaces para revisar: la copia de la foto propuesta (`null` si no hay o no
/// se pudo leer) y las 3 capturas.
typedef ReviewPhotoUrls = ({String? proposed, List<String> captures});

enum IdentityDecisionType { approved, rejectedPhotos, rejectedData, unlocked }

/// `conductores_estado/{uid}/decisiones/{id}`: cuándo, qué y por qué (RF-23).
/// Sin capturas ni enlaces.
class IdentityDecision {
  const IdentityDecision({required this.type, this.reason, this.at});

  final IdentityDecisionType type;
  final String? reason;
  final DateTime? at;
}
