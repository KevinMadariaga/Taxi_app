import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';

/// [SessionRepository] en memoria.
class FakeSessionRepository implements SessionRepository {
  FakeSessionRepository({this.cached = const CachedSession()});

  /// Lo que devuelve [read] (la caché "del dispositivo").
  CachedSession cached;

  /// Usuarios guardados con [save], en orden.
  final List<AppUser> saved = [];

  @override
  Future<void> save(AppUser user) async => saved.add(user);

  @override
  Future<CachedSession> read() async => cached;

  @override
  Future<void> remember({required UserRole role, bool? profileComplete}) async {
    cached = CachedSession(
      role: role,
      profileComplete: profileComplete ?? cached.profileComplete,
    );
  }
}
