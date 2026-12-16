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

  /// Clave de siempre (`bienvenida_vista_<uid>`): cambiarla volvería a
  /// mostrar la bienvenida a todos al actualizar.
  Future<bool> readWelcomeShown(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(
        'bienvenida_vista_$uid',
      ) ==
      true;

  Future<void> writeWelcomeShown(String uid) async =>
      (await SharedPreferences.getInstance()).setBool(
        'bienvenida_vista_$uid',
        true,
      );

  static const _pickupHintKey = 'aviso_recogida_visto_en';

  /// Última vez que salió el globo de la dirección de recogida.
  Future<DateTime?> readPickupHintShownAt() async {
    final ms = (await SharedPreferences.getInstance()).getInt(_pickupHintKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> writePickupHintShownAt(DateTime at) async =>
      (await SharedPreferences.getInstance()).setInt(
        _pickupHintKey,
        at.millisecondsSinceEpoch,
      );

  /// Escribe solo lo que no es `null`.
  Future<void> write({String? role, bool? profileComplete}) async {
    final prefs = await SharedPreferences.getInstance();
    if (role != null) await prefs.setString(_roleKey, role);
    if (profileComplete != null) {
      await prefs.setBool(_profileCompleteKey, profileComplete);
    }
  }
}
