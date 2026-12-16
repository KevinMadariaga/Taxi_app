import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/client_rating/client_rating_firestore_service.dart';
import 'package:taxi_app/domain/models/client_rating.dart';

import 'client_rating_repository.dart';

class ClientRatingRepositoryFirebase implements ClientRatingRepository {
  ClientRatingRepositoryFirebase({
    required ClientRatingFirestoreService service,
  }) : _service = service;

  final ClientRatingFirestoreService _service;

  @override
  Future<ClientRating?> get(String clientId) async {
    try {
      return await _service.get(clientId);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'client_rating');
      return null;
    }
  }
}
