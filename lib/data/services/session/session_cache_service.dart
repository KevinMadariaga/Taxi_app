import 'package:shared_preferences/shared_preferences.dart';

/// Caché local de la sesión, usada SOLO para abrir la app sin red.
///
/// Las claves son las de siempre (`user_role`, `profile_complete`): si
/// cambiaran, los usuarios que actualicen la app perderían el respaldo
/// offline.
class SessionCacheService {
  static const _roleKey = 'user_role';
  static const _profileCompleteKey = 'profile_complete';

  Future<String?> readRole() async =>
      (await SharedPreferences.getInstance()).getString(_roleKey);

  Future<bool?> readProfileComplete() async =>
      (await SharedPreferences.getInstance()).getBool(_profileCompleteKey);

  /// Escribe solo lo que no es `null`.
  Future<void> write({String? role, bool? profileComplete}) async {
    final prefs = await SharedPreferences.getInstance();
    if (role != null) await prefs.setString(_roleKey, role);
    if (profileComplete != null) {
      await prefs.setBool(_profileCompleteKey, profileComplete);
    }
  }
}
