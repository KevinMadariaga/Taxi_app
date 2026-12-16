/// Viaje en curso que se reabre al abrir la app.
class ResumedTrip {
  const ResumedTrip(this.id, {required this.asDriver});

  final String id;
  final bool asDriver;
}
