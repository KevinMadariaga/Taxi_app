import 'package:taxi_app/data/repositories/client_rating/client_rating_repository.dart';
import 'package:taxi_app/domain/models/client_rating.dart';

/// [ClientRatingRepository] en memoria; [requested] anota cada lectura.
class FakeClientRatingRepository implements ClientRatingRepository {
  FakeClientRatingRepository([this.ratings = const {}]);

  final Map<String, ClientRating> ratings;
  final requested = <String>[];

  @override
  Future<ClientRating?> get(String clientId) async {
    requested.add(clientId);
    return ratings[clientId];
  }
}
