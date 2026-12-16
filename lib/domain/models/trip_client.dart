/// El cliente como lo ve el conductor en la solicitud.
class TripClient {
  const TripClient({required this.id, required this.name, this.photoUrl = ''});

  final String id;
  final String name;
  final String photoUrl;
}
