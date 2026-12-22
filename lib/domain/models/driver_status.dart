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
  });

  /// Sin documento: sin validar y sin saldo.
  static const empty = DriverStatus();

  // Mismos números que `functions/condicion_conductor.js`.
  static const minBalance = 2000;
  static const commissionPercent = 10;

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

  /// Nivel "puede recibir y aparecer" de RF-2: el saldo no cuenta.
  bool canReceive(DateTime now) {
    final pause = pausedUntil;
    return identity == IdentityState.verified &&
        !disabled &&
        (pause == null || !pause.isAfter(now));
  }

  int get attemptsLeft => (maxAttempts - attemptsUsed).clamp(0, maxAttempts);

  /// Aviso fijo del inicio (RF-22); no en la primera carrera.
  bool get lowBalance => !firstTripPending && balance < minBalance;
}

/// `config/comision`: desde cuándo rige la comisión (RF-64) y el grupo de
/// prueba que la usa antes (D-7).
class CommissionProgram {
  const CommissionProgram({this.startsAt, this.testers = const {}});

  static const none = CommissionProgram();

  final DateTime? startsAt;
  final Map<String, DateTime> testers;

  /// Igual que `modoNuevo` de `functions/condicion_conductor.js`.
  bool activeFor(String uid, DateTime now) {
    final dates = [?startsAt, ?testers[uid]];
    return dates.any((d) => !d.isAfter(now));
  }
}
