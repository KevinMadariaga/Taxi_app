/// Pausa del conductor por cancelar demasiado. La decide y la escribe solo el
/// servidor (`functions/sanciones.js`); aquí se usa para avisar antes de
/// cancelar y para la cuenta regresiva.
class DriverPause {
  const DriverPause({this.cancellations = const [], this.until});

  static const none = DriverPause();

  // Mismos números que `functions/sanciones.js`: mantenerlos alineados.
  static const maxCancellations = 5;
  static const window = Duration(hours: 24);
  static const duration = Duration(minutes: 15);

  final List<DateTime> cancellations;
  final DateTime? until;

  /// Lo que falta de pausa; [Duration.zero] si no hay o ya venció.
  Duration remaining(DateTime now) {
    final end = until;
    if (end == null || !end.isAfter(now)) return Duration.zero;
    return end.difference(now);
  }

  /// Aviso para la confirmación de cancelar cuando está cerca del límite;
  /// `null` si todavía le sobran.
  String? cancelWarning(DateTime now) {
    final count = cancellations.where((t) => now.difference(t) < window).length;
    if (count >= maxCancellations) {
      return 'Llevas $count cancelaciones hoy: si cancelas este viaje tendrás '
          'una pausa de ${duration.inMinutes} min sin recibir solicitudes.';
    }
    if (count == maxCancellations - 1) {
      return 'Llevas $count cancelaciones hoy. Al pasar de $maxCancellations '
          'tendrás una pausa de ${duration.inMinutes} min sin recibir '
          'solicitudes.';
    }
    return null;
  }
}
