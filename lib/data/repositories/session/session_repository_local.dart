import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/driver_presence/driver_presence_firestore_service.dart';
import 'package:taxi_app/data/services/location/background_tracking_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/session/session_cache_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';

import 'session_repository.dart';

class SessionRepositoryLocal implements SessionRepository {
  SessionRepositoryLocal({
    required SessionCacheService cache,
    required FirebaseAuthService auth,
    required DriverPresenceFirestoreService presence,
    required BackgroundTrackingService oldTracking,
    required PushService push,
    required LocalNotificationsService notifications,
  }) : _cache = cache,
       _auth = auth,
       _presence = presence,
       _oldTracking = oldTracking,
       _push = push,
       _notifications = notifications;

  final SessionCacheService _cache;
  final FirebaseAuthService _auth;
  final DriverPresenceFirestoreService _presence;
  final BackgroundTrackingService _oldTracking;
  final PushService _push;
  final LocalNotificationsService _notifications;

  @override
  Future<void> save(AppUser user) => _quiet(() async {
    await _cache.writeSession(role: user.role.value, uid: user.id);
    await _cache.write(profileComplete: user.hasCompleteProfile);
    await _push.refreshToken();
  });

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
  Future<String?> cachedName() async {
    try {
      final name = (await _cache.readName())?.trim() ?? '';
      return name.isEmpty ? null : name;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return null;
    }
  }

  @override
  Stream<String> get cachedNameChanges =>
      _cache.nameChanges.map((n) => n.trim()).where((n) => n.isNotEmpty);

  @override
  Future<void> cacheName(String name) =>
      _quiet(() => _cache.writeName(name.trim()));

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

  @override
  Future<bool> takePaymentsHint(String uid) async {
    try {
      if (await _cache.readPaymentsHintShown(uid)) return false;
      await _cache.writePaymentsHintShown(uid);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return false;
    }
  }

  @override
  Future<bool> takeBackgroundNotice(String uid) async {
    try {
      if (await _cache.readBackgroundNoticeShown(uid)) return false;
      await _cache.writeBackgroundNoticeShown(uid);
      return true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return false;
    }
  }

  @override
  Future<bool> takeIdentityHint(String uid) async {
    try {
      if (await _cache.readIdentityHintShown(uid)) return false;
      await _cache.writeIdentityHintShown(uid);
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

  @override
  Future<bool> hasActiveTrip() async {
    try {
      return (await _cache.readActiveTrip() ?? '').isNotEmpty;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
      return true;
    }
  }

  @override
  Future<void> rememberActiveTrip(String requestId) =>
      _quiet(() => _cache.writeActiveTrip(requestId));

  @override
  Future<void> forgetActiveTrip() => _quiet(_cache.clearActiveTrip);

  @override
  Future<void> clearLocal() => _quiet(_cache.clear);

  @override
  Future<void> logout() async {
    // Con la sesión abierta: las reglas de Firestore lo exigen.
    await _quiet(_push.unlink);
    final uid = _auth.currentUserId;
    if (uid != null) {
      // Si era un conductor conectado, sale del mapa de los clientes. Sin red
      // la escritura no terminaría nunca: queda guardada y sale después.
      await _quiet(
        () => _presence
            .remove(uid)
            .timeout(const Duration(seconds: 3), onTimeout: () {}),
      );
    }
    await _quiet(_oldTracking.stop);
    await _quiet(_notifications.cancelAll);
    await _quiet(_cache.clear);
    await _quiet(_auth.signOut);
    // Otra vez: algo pudo guardarse mientras se cerraba.
    await _quiet(_cache.clear);
  }

  Future<void> _quiet(Future<void> Function() action) async {
    try {
      await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'session_repository_local');
    }
  }
}
