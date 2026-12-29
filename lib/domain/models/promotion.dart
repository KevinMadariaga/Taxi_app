/// Público de una promoción. [value] es lo que se guarda en Firestore y lo
/// que valida `enviarPromocion` (functions/index.js).
enum PromotionAudience {
  clients('clientes'),
  drivers('conductores'),
  everyone('todos');

  const PromotionAudience(this.value);
  final String value;

  /// Uno desconocido cuenta como para todos.
  static PromotionAudience from(Object? value) => values.firstWhere(
    (a) => a.value == value,
    orElse: () => PromotionAudience.everyone,
  );
}

/// Promoción del admin (`promociones/{id}`): llega por notificación y sale
/// como ventana en el inicio.
class Promotion {
  const Promotion({
    required this.id,
    required this.title,
    required this.body,
    required this.imageUrl,
    required this.audience,
    this.expiresAt,
    this.sentAt,
    this.testers = const [],
    this.forMe = true,
  });

  final String id;
  final String title;
  final String body;

  /// `''` = sin imagen.
  final String imageUrl;
  final PromotionAudience audience;
  final DateTime? expiresAt;

  /// `null` un instante, hasta que llega la hora del servidor.
  final DateTime? sentAt;

  /// Vacío: es para el público elegido. Con usuarios, es una prueba.
  final List<String> testers;

  /// `false`: es una prueba y este usuario no está en ella.
  final bool forMe;

  bool get isTest => testers.isNotEmpty;

  bool isFor(PromotionAudience who) =>
      audience == PromotionAudience.everyone || audience == who;

  bool isActive(DateTime now) => expiresAt == null || expiresAt!.isAfter(now);
}

/// La que sale sola en el inicio: la más reciente de [recent] (más nueva
/// primero) que sea para [audience], siga vigente y no se haya visto.
Promotion? promotionToShow(
  List<Promotion> recent, {
  required PromotionAudience audience,
  required Set<String> seen,
  required DateTime now,
}) {
  for (final p in recent) {
    if (p.forMe &&
        p.isFor(audience) &&
        p.isActive(now) &&
        !seen.contains(p.id)) {
      return p;
    }
  }
  return null;
}
