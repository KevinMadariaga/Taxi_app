/// Segundos que le quedan al cliente para confirmar que va en camino (estado
/// `en espera`), contados desde [since], la hora del servidor: así los dos
/// teléfonos muestran lo mismo aunque uno abra la pantalla tarde.
///
/// Sin [since] (viaje viejo, o el dato aún no llega) queda el [total].
int waitingSecondsLeft({
  required DateTime? since,
  required DateTime now,
  int total = 180,
}) {
  if (since == null) return total;
  // Acotado: con el reloj del teléfono atrasado daría más del total.
  return (total - now.difference(since).inSeconds).clamp(0, total);
}
