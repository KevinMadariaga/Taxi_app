import 'package:taxi_app/domain/models/client_rating.dart';

abstract class ClientRatingRepository {
  /// Promedio del cliente, o `null` si todavía nadie lo calificó o no se pudo
  /// leer.
  Future<ClientRating?> get(String clientId);
}
