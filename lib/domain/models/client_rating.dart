/// Promedio de las calificaciones que los conductores le han dado a un
/// cliente. Lo calcula el servidor.
class ClientRating {
  const ClientRating({required this.average, required this.count});

  final double average;
  final int count;
}
