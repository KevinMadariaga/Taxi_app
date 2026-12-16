import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/recent_places/recent_places_service.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

import 'recent_places_repository.dart';

class RecentPlacesRepositoryLocal implements RecentPlacesRepository {
  RecentPlacesRepositoryLocal({
    required FirebaseAuthService auth,
    required RecentPlacesService service,
  }) : _auth = auth,
       _service = service;

  final FirebaseAuthService _auth;
  final RecentPlacesService _service;

  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on Exception catch (e) {
      return Result.error(e);
    } catch (e) {
      return Result.error(Exception(e.toString()));
    }
  }

  @override
  Future<Result<List<RecentPlace>>> getRecent() =>
      _guard(() => _service.getAll(_auth.currentUserId));

  @override
  Future<Result<void>> add(RecentPlace place) =>
      _guard(() => _service.add(_auth.currentUserId, place));
}
