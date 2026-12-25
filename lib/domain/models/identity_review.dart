import 'driver_status.dart';
import 'vehicle_card.dart';

/// Lo que el administrador tiene por revisar (RF-17): un envío de fotos
/// "En revisión" de un cliente o un conductor, un registro de conductor sin
/// fotos de una cuenta ya validada (RF-33) o una tarjeta de propiedad suelta
/// (RF-38). Nombre, vehículo y placa están en el perfil (`usuarios/{uid}`).
class IdentityReview {
  const IdentityReview({
    required this.driverId,
    this.submission,
    this.card,
    this.status = DriverStatus.empty,
  });

  /// Envío de fotos; `null` si [status] no tiene uno en revisión.
  static IdentityReview? of(String driverId, DriverStatus status) =>
      switch (status.submission) {
        final submission? when status.identity == IdentityState.inReview =>
          IdentityReview(
            driverId: driverId,
            submission: submission,
            card: _registrationCard(status),
            status: status,
          ),
        _ => null,
      };

  /// Registro sin fotos: identidad validada y registro pendiente.
  static IdentityReview? registrationOf(String driverId, DriverStatus status) =>
      status.identity == IdentityState.verified &&
          status.registration?.pending == true
      ? IdentityReview(
          driverId: driverId,
          card: _registrationCard(status),
          status: status,
        )
      : null;

  /// Una revisión por cada tarjeta suelta de la cuenta (carro y moto).
  static List<IdentityReview> cardsOf(String driverId, DriverStatus status) => [
    for (final card in status.cards.values)
      if (card.isLoose)
        IdentityReview(driverId: driverId, card: card, status: status),
  ];

  /// La tarjeta que va con el registro: en revisión o, si se reutilizó al
  /// reenviar, ya aprobada.
  static VehicleCard? _registrationCard(DriverStatus status) =>
      switch (status.cards[status.registration?.cardType]) {
        final card?
            when card.state == CardState.approved ||
                card.state == CardState.inReview && card.withRegistration =>
          card,
        _ => null,
      };

  /// La cuenta (cliente o conductor); el nombre viene de antes de la 004.
  final String driverId;

  /// `null` en un registro sin fotos ([isRegistration]) y en una tarjeta
  /// suelta ([isCard]).
  final IdentitySubmission? submission;

  /// La tarjeta suelta, o la del registro en revisión; su `submissionId` es
  /// la `tarjetaVista` al aprobar (D-19).
  final VehicleCard? card;

  /// Intentos, último rechazo, foto ya aprobada, rol y registro.
  final DriverStatus status;

  /// Tarjeta suelta: se decide con `tarjetaDecidir`.
  bool get isCard => submission == null && card?.isLoose == true;

  bool get isRegistration => submission == null && !isCard;

  /// Qué se decide al abrirla.
  ValidationStep get step => submission != null
      ? ValidationStep.identity
      : isCard
      ? ValidationStep.card
      : ValidationStep.registration;

  /// Etiqueta de RF-15 con el rol actual; un registro o una tarjeta es
  /// siempre "Conductor" (RF-33).
  AccountRole get role =>
      submission == null ? AccountRole.driver : status.accountRole;

  /// Para ordenar por antigüedad: el envío, la tarjeta suelta o el registro.
  DateTime? get submittedAt =>
      submission?.submittedAt ??
      (isCard ? card!.submittedAt : status.registration?.submittedAt);
}

/// Pestañas de la lista de pendientes (RF-17).
enum ReviewFilter {
  drivers,
  clients;

  bool includes(IdentityReview review) => switch (this) {
    drivers => review.role == AccountRole.driver,
    clients => review.role == AccountRole.client,
  };

  /// "N clientes por validar" sale de [clients] (RF-18).
  int count(List<IdentityReview> reviews) => reviews.where(includes).length;
}

/// Respuesta de aprobar unas fotos (D-16): rol al decidir y si quedó
/// activado, para decirle al administrador qué se aplicó (RF-15, RF-16).
class IdentityApproval {
  const IdentityApproval({
    required this.identity,
    required this.role,
    required this.activated,
    this.registrationPending = false,
  });

  final IdentityState identity;
  final AccountRole role;
  final bool activated;

  /// Falta decidir su registro de conductor, con su tarjeta y su vehículo.
  final bool registrationPending;

  /// El rol cambió entre abrir la revisión y decidir.
  bool roleChanged(AccountRole seen) => role != seen;
}

/// Enlaces para revisar: la copia de la foto propuesta (`null` si no hay o no
/// se pudo leer) y las 3 capturas.
typedef ReviewPhotoUrls = ({String? proposed, List<String> captures});

/// Enlaces del frente y el reverso de una tarjeta de propiedad.
typedef CardPhotoUrls = ({String front, String back});

/// Qué falla en un registro de conductor rechazado: la tarjeta (se borran sus
/// fotos) o el vehículo (se borran foto, modelo y color).
enum RejectedPart {
  card('tarjeta'),
  vehicle('vehiculo');

  const RejectedPart(this.key);

  /// Lo que espera el servidor en `parte`.
  final String key;
}

enum IdentityDecisionType { approved, rejectedPhotos, rejectedData, unlocked }

/// `conductores_estado/{uid}/decisiones/{id}`: cuándo, qué y por qué (RF-23).
/// Sin capturas ni enlaces.
class IdentityDecision {
  const IdentityDecision({
    required this.type,
    this.reason,
    this.at,
    this.isIdentity = true,
  });

  final IdentityDecisionType type;
  final String? reason;
  final DateTime? at;

  /// `false` si fue sobre el registro o la tarjeta, no sobre las fotos.
  final bool isIdentity;
}
