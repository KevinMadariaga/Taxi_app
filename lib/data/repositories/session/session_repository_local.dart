import 'package:taxi_app/core/services/auth_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';

import 'session_repository.dart';

class SessionRepositoryLocal implements SessionRepository {
  SessionRepositoryLocal({
    required SessionCacheService cache,
    AuthService? legacySession,
  }) : _cache = cache,
       _legacySession = legacySession ?? AuthService();

  final SessionCacheService _cache;

  // ponytail: AuthService (legacy) todavía guarda is_logged_in, user_uid,
  // SessionHelper y refresca el token FCM. Se reutiliza en vez de duplicarlo;
  // se reemplaza cuando se migre "sesión/logout".
  final AuthService _legacySession;

  @override
  Future<void> save(AppUser user) async {
    try {
      await _legacySession.saveUserSession(
        // Antes siempre 'cliente', también para admin y conductor: sin red,
        // un admin abría la app en el home del cliente.
        role: user.role.value,
        isLoggedIn: true,
        uid: user.id,
      );
      await _cache.write(profileComplete: user.hasCompleteProfile);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
    }
  }

  @override
  Future<CachedSession> read() async {
    try {
      final role = await _cache.readRole();
      return CachedSession(
        role: (role ?? '').isEmpty ? null : UserRole.fromValue(role),
        profileComplete: await _cache.readProfileComplete(),
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return const CachedSession();
    }
  }

  @override
  Future<void> remember({required UserRole role, bool? profileComplete}) async {
    try {
      await _cache.write(role: role.value, profileComplete: profileComplete);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
    }
  }
}
