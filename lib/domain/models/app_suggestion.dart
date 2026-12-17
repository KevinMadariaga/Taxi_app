/// Opinión sobre la app (`sugerencias/{id}`), para el administrador.
class AppSuggestion {
  const AppSuggestion({
    required this.id,
    this.fromDriver = false,
    this.message = '',
    this.stars = 0,
    this.createdAt,
    this.seen = false,
  });

  final String id;
  final bool fromDriver;
  final String message;

  /// 0 si no calificó.
  final int stars;
  final DateTime? createdAt;
  final bool seen;
}
