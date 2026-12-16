import 'package:taxi_app/core/helpers/session_helper.dart';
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

  // ponytail: el nombre sigue en `SessionHelper` (legacy): el perfil lo edita
  // y emite por su stream. Se mueve aquí al migrar "perfil".
  @override
  Future<String?> cachedName() async {
    try {
      final name = (await SessionHelper.getCachedName())?.trim() ?? '';
      return name.isEmpty ? null : name;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return null;
    }
  }

  @override
  Stream<String> get cachedNameChanges => SessionHelper.cachedNameStream
      .map((n) => n?.trim() ?? '')
      .where((n) => n.isNotEmpty);

  @override
  Future<void> cacheName(String name) async {
    try {
      await SessionHelper.saveCachedName(name.trim());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
    }
  }

  @override
  Future<bool> takeFirstWelcome(String uid) async {
    try {
      if (await _cache.readWelcomeShown(uid)) return false;
      await _cache.writeWelcomeShown(uid);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return false;
    }
  }

  static const _pickupHintEvery = Duration(days: 1);

  @override
  Future<bool> takePickupHint() async {
    try {
      final now = DateTime.now();
      final last = await _cache.readPickupHintShownAt();
      // `abs`: si el reloj del teléfono se atrasó, no queda callado meses.
      if (last != null && now.difference(last).abs() < _pickupHintEvery) {
        return false;
      }
      await _cache.writePickupHintShownAt(now);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return false;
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

  // ponytail: claves de `SessionHelper` (legacy), las leen el arranque y el
  // vigilante de cierre de la app.
  @override
  Future<void> rememberActiveTrip(String requestId) =>
      _quiet(() => SessionHelper.setActiveSolicitud(requestId));

  @override
  Future<void> forgetActiveTrip() => _quiet(() async {
    await SessionHelper.clearActiveSolicitud();
    await SessionHelper.clearActiveSolicitudScreen();
  });

  @override
  Future<void> clearLocal() => _quiet(() async {
    await _cache.clearProfileComplete();
    await SessionHelper.clearSession();
    await SessionHelper.clearActiveSolicitudScreen();
  });

  @override
  Future<void> logout() => _quiet(_legacySession.logout);

  Future<void> _quiet(Future<void> Function() action) async {
    try {
      await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
    }
  }
}
