import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/utils/result.dart';

/// Guarda el perfil editado y lleva el nombre nuevo al saludo del inicio y a
/// Auth: si no, el chat de soporte seguía mostrando el del proveedor.
class UpdateProfileUseCase {
  UpdateProfileUseCase({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
  }) : _auth = auth,
       _users = users,
       _session = session;

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;

  Future<Result<void>> call(String uid, ProfileChanges changes) async {
    final saved = await _users.updateProfile(uid, changes);
    if (saved is Error) return saved;

    final firstName = changes.firstName.trim();
    if (firstName.isNotEmpty) await _session.cacheName(firstName);
    await _auth.syncDisplayName('$firstName ${changes.lastName.trim()}'.trim());
    return saved;
  }
}
