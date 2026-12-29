import 'vehicle_card.dart';

/// Validación de identidad (spec 002), como la guarda el servidor en
/// `conductores_estado/{uid}.identidad`.
enum IdentityState { unverified, inReview, rejected, blocked, verified }

/// Último rechazo de la validación de identidad.
class IdentityRejection {
  const IdentityRejection({
    required this.byPhotos,
    required this.reason,
    this.at,
  });

  /// `true` si fue por las fotos (gasta un intento); si no, por los datos.
  final bool byPhotos;
  final String reason;
  final DateTime? at;
}

/// Envío de fotos que está en revisión (`conductores_estado/{uid}.envio`).
class IdentitySubmission {
  const IdentitySubmission({
    required this.id,
    this.submittedAt,
    this.capturePaths = const [],
    this.proposedPhotoUrl,
    this.referencePath,
  });

  /// El `envioId` que se decide: si ya no es el que está en revisión, el
  /// servidor responde que ya se resolvió (RF-24).
  final String id;
  final DateTime? submittedAt;

  /// Rutas en Storage de las 3 capturas; solo las lee un administrador.
  final List<String> capturePaths;

  /// La foto de perfil que se aprueba si coincide con las capturas, como
  /// estaba al enviar. Puede haberse borrado después: se muestra
  /// [referencePath] y esta solo si no hay copia.
  final String? proposedPhotoUrl;

  /// Copia de esa foto que hizo el servidor al enviar
  /// (`validaciones/{uid}/{envioId}/referencia.jpg`); solo la lee un
  /// administrador.
  final String? referencePath;
}

/// Rol de la cuenta como lo copia el servidor en `rolCuenta` (004 D-8). Sin
/// el campo es conductor: antes de la 004 solo enviaban conductores.
enum AccountRole { client, driver }

/// Estado del registro de conductor (004 D-15, RF-25): aprobado (activado),
/// en revisión, por corregir, por enviar (validado sin registro pendiente)
/// o sin registro.
/// [blocked]: lo envió, pero la identidad quedó bloqueada; nadie lo
/// revisará y no se reenvía: va a soporte (004 RF-32).
enum RegistrationState {
  none,
  pending,
  rejected,
  unconfirmed,
  approved,
  blocked,
}

/// Lo que aprueba el administrador, en orden: un conductor pasa por los tres;
/// un cliente, solo por el primero.
enum ValidationStep { identity, registration, card }

/// Último registro de conductor (`conductores_estado/{uid}.registro`), que
/// anota el servidor al enviar "Ser conductor".
class DriverRegistration {
  const DriverRegistration({
    this.submittedAt,
    this.pending = false,
    this.rejection,
    this.cardType,
  });

  final DateTime? submittedAt;

  /// Se envió con la identidad ya validada y espera la revisión sin fotos.
  final bool pending;

  /// Rechazado por los datos, el vehículo o la placa (nunca por las fotos).
  final IdentityRejection? rejection;

  /// Tipo del vehículo cuya tarjeta va con el registro (`registro.tarjeta`);
  /// `null` en un registro sin tarjeta (1.0.13 o anterior a la 004).
  final String? cardType;

  bool get hasCard => cardType != null;
}

/// Quién quitó la activación (`activacionQuitada`): `quitar_conductor` o
/// `panel_anterior`.
class ActivationRemoval {
  const ActivationRemoval({required this.origin, this.at});

  final String origin;
  final DateTime? at;
}

/// Carrera asignada cuyo cobro el servidor todavía no ha aplicado.
class ActiveTrip {
  const ActiveTrip({
    required this.id,
    this.failures = 0,
    this.underReview = false,
  });

  final String id;

  /// Veces que falló el cobro (RF-13).
  final int failures;

  /// A las 72 h sin cobrar queda para un ajuste del administrador.
  final bool underReview;
}

/// `conductores_estado/{uid}`: lo escribe solo el servidor. En la app es solo
/// para mostrar; quien decide si puede recibir o aceptar es el servidor
/// (`functions/condicion_conductor.js`, D-3 del plan).
class DriverStatus {
  const DriverStatus({
    this.identity = IdentityState.unverified,
    this.attemptsUsed = 0,
    this.lastRejection,
    this.submission,
    this.consented = false,
    this.approvedPhotoUrl,
    this.disabled = false,
    this.pausedUntil,
    this.balance = 0,
    this.firstTripPending = true,
    this.activeTrip,
    this.pendingReview = false,
    this.testerSince,
    this.isActivated = false,
    this.activatedAt,
    this.accountRole = AccountRole.driver,
    this.registration,
    this.activationRemoval,
    this.cards = const {},
    this.cardInUse = false,
  });

  /// Sin documento: sin validar y sin saldo.
  static const empty = DriverStatus();

  // Mismos números que `functions/condicion_conductor.js`.
  static const minBalance = 2000;
  static const commissionPercent = 5;

  static const topUpMessage =
      'Abona a tus comisiones para aceptar nuevas solicitudes';

  /// Igual que `MAX_INTENTOS` de `functions/identidad.js`.
  static const maxAttempts = 3;

  final IdentityState identity;
  final int attemptsUsed;
  final IdentityRejection? lastRejection;

  /// Las fotos que envió; `null` si no hay un envío.
  final IdentitySubmission? submission;

  /// Autorizó el tratamiento de sus datos (002 RF-8).
  final bool consented;

  /// La foto que ya se le había aprobado, para comparar (RF-17).
  final String? approvedPhotoUrl;
  final bool disabled;
  final DateTime? pausedUntil;

  /// Saldo para comisiones de carreras, en pesos.
  final int balance;

  /// Todavía no gasta su primera carrera sin comisión: acepta sin saldo.
  final bool firstTripPending;
  final ActiveTrip? activeTrip;

  /// Un cobro quedó sin aplicar y lo revisa un administrador.
  final bool pendingReview;

  /// Desde cuándo rige la comisión para él por estar en el grupo de prueba
  /// (`pruebaDesde`, copiado por el servidor de `config/comision.pruebas`).
  final DateTime? testerSince;

  /// "Conductor activado" (`activadoEn != null`, 004 D-1): lo pone un
  /// administrador al aprobar; es aparte de la identidad.
  final bool isActivated;
  final DateTime? activatedAt;
  final AccountRole accountRole;

  /// `null` si nunca envió "Ser conductor" desde la 004.
  final DriverRegistration? registration;
  final ActivationRemoval? activationRemoval;

  /// Tarjetas de propiedad por tipo (`carro`, `moto`).
  final Map<String, VehicleCard> cards;

  /// `tarjetaEnUso` (004 D-18): la del vehículo en uso está aprobada.
  final bool cardInUse;

  /// El primer paso que falta por aprobar; `null` = conductor validado.
  ValidationStep? get missingStep => identity != IdentityState.verified
      ? ValidationStep.identity
      : !isActivated
      ? ValidationStep.registration
      : !cardInUse
      ? ValidationStep.card
      : null;

  /// Nivel "puede recibir y aparecer" de RF-2: el saldo no cuenta. Igual que
  /// `puedeRecibir` de `functions/condicion_conductor.js`. [requiresCard]:
  /// `config/comision.exigirTarjeta` (004 RF-19).
  bool canReceive(DateTime now, {bool requiresCard = false}) {
    final pause = pausedUntil;
    return identity == IdentityState.verified &&
        isActivated &&
        !disabled &&
        (pause == null || !pause.isAfter(now)) &&
        (!requiresCard || cardInUse);
  }

  /// D-15: solo con este documento, sin leer `usuarios`.
  RegistrationState get registrationState {
    if (isActivated) return RegistrationState.approved;
    if (registration?.pending == true) return RegistrationState.pending;
    if (registration?.rejection != null) {
      // Rechazado "por los datos" y después bloqueada por las fotos: ya no se
      // puede corregir, gana el bloqueo (respuesta 30).
      return identity == IdentityState.blocked
          ? RegistrationState.blocked
          : RegistrationState.rejected;
    }
    // Enviado sin la identidad validada: se decide con las fotos (RF-16,
    // RF-32). Validado, sin `pendiente`, salió de la lista (RF-16): por enviar.
    if (registration?.submittedAt != null &&
        identity != IdentityState.verified) {
      return identity == IdentityState.blocked
          ? RegistrationState.blocked
          : RegistrationState.pending;
    }
    if (identity == IdentityState.verified) {
      return RegistrationState.unconfirmed;
    }
    return RegistrationState.none;
  }

  int get attemptsLeft => (maxAttempts - attemptsUsed).clamp(0, maxAttempts);

  /// Aviso fijo del inicio (RF-22); no en la primera carrera.
  bool get lowBalance => !firstTripPending && balance < minBalance;
}

/// `config/comision`: desde cuándo rige la comisión (RF-64) y desde cuándo
/// terminó la membresía (RF-72). La lista del grupo de prueba no se lee: cada
/// conductor tiene su fecha en [DriverStatus.testerSince] (D-18).
class CommissionProgram {
  const CommissionProgram({
    this.startsAt,
    this.membershipEndedAt,
    this.requiresCard = false,
  });

  static const none = CommissionProgram();

  final DateTime? startsAt;

  /// `finMembresia`: lo registra "Terminar membresías".
  final DateTime? membershipEndedAt;

  /// `exigirTarjeta` (004 D-20); sin el campo, apagada.
  final bool requiresCard;

  /// Igual que `modoNuevo` de `functions/condicion_conductor.js`.
  bool activeFor(DriverStatus status, DateTime now) =>
      [?startsAt, ?status.testerSince].any((d) => !d.isAfter(now));

  /// La fecha futura más cercana en que cambia la fase de este conductor o
  /// termina su pausa, para programar el cambio sin reiniciar (CA-55); `null`
  /// si no hay.
  DateTime? nextChange(DriverStatus status, DateTime now) {
    final future = [
      ?startsAt,
      ?status.testerSince,
      ?status.pausedUntil,
    ].where((d) => d.isAfter(now)).toList()..sort();
    return future.firstOrNull;
  }

  /// Igual que `membresiaTerminada` de `functions/condicion_conductor.js`:
  /// con el fin de la membresía o la entrada en vigor.
  bool membershipOver(DateTime now) =>
      [?membershipEndedAt, ?startsAt].any((d) => !d.isAfter(now));
}
