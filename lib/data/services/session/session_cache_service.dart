import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lo que el teléfono recuerda de la sesión: con qué abrir la app sin red, el
/// nombre y el viaje en curso.
///
/// Las claves son las de siempre: si cambiaran, quienes actualicen la app
/// perderían su respaldo.
class SessionCacheService {
  static const _roleKey = 'user_role';
  static const _profileCompleteKey = 'profile_complete';
  static const _loggedInKey = 'is_logged_in';
  static const _uidKey = 'user_uid';
  static const _nameKey = 'cached_user_name';
  static const _activeTripKey = 'active_solicitud_id';
  static const _activeTripScreenKey = 'active_solicitud_screen';

  /// Las escribían versiones anteriores; aquí solo se leen o se borran.
  static const _oldDriverTripKey = 'conductor_solicitud_activa';
  static const _oldClientTripKey = 'cliente_solicitud_activa';
  static const _oldProgressPrefix = 'solicitud_progreso_';

  final _names = StreamController<String>.broadcast();

  /// Cambios del nombre guardado.
  Stream<String> get nameChanges => _names.stream;

  Future<String?> readName() => _read(_nameKey);

  Future<void> writeName(String name) async {
    await _write(_nameKey, name);
    _names.add(name);
  }

  Future<String?> _read(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  Future<void> _write(String key, String value) async =>
      (await SharedPreferences.getInstance()).setString(key, value);

  Future<void> writeSession({required String role, required String uid}) async {
    await (await SharedPreferences.getInstance()).setBool(_loggedInKey, true);
    await _write(_roleKey, role);
    if (uid.isNotEmpty) await _write(_uidKey, uid);
  }

  Future<String?> readActiveTrip() => _read(_activeTripKey);

  Future<void> writeActiveTrip(String tripId) => _write(_activeTripKey, tripId);

  /// La pantalla que tenía abierta ese viaje.
  Future<String?> readActiveTripScreen() => _read(_activeTripScreenKey);

  Future<void> writeActiveTripScreen(String screen) =>
      _write(_activeTripScreenKey, screen);

  Future<void> clearActiveTrip() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeTripKey);
    await prefs.remove(_activeTripScreenKey);
  }

  /// Borra todo lo de la cuenta: nada suyo le queda a quien entre después en
  /// este teléfono.
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString(_uidKey) ?? '';
    for (final key in const [
      _loggedInKey,
      _roleKey,
      _uidKey,
      _nameKey,
      _profileCompleteKey,
      _activeTripKey,
      _activeTripScreenKey,
      _oldDriverTripKey,
      _oldClientTripKey,
    ]) {
      await prefs.remove(key);
    }
    const tripPrefixes = [_oldProgressPrefix, 'route_cache_', 'trip_cache_'];
    for (final key in prefs.getKeys().toList()) {
      if (tripPrefixes.any(key.startsWith)) await prefs.remove(key);
    }
    if (uid.isNotEmpty) await _deletePhotos(uid);
  }

  /// Copias locales de las fotos que guardaban versiones anteriores.
  Future<void> _deletePhotos(String uid) async {
    final dir = await getApplicationDocumentsDirectory();
    for (final name in ['profile_$uid', 'vehicle_$uid']) {
      for (final type in ['jpg', 'webp']) {
        final file = File('${dir.path}/$name.$type');
        if (file.existsSync()) await file.delete();
      }
    }
  }

  Future<String?> readRole() => _read(_roleKey);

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

  /// Globo "Configura tus medios de pago" del conductor.
  Future<bool> readPaymentsHintShown(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(
        'aviso_medios_pago_visto_$uid',
      ) ==
      true;

  Future<void> writePaymentsHintShown(String uid) async =>
      (await SharedPreferences.getInstance()).setBool(
        'aviso_medios_pago_visto_$uid',
        true,
      );

  /// Explicación de la ubicación en segundo plano, al conectarse.
  Future<bool> readBackgroundNoticeShown(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(
        'aviso_ubicacion_segundo_plano_visto_$uid',
      ) ==
      true;

  Future<void> writeBackgroundNoticeShown(String uid) async =>
      (await SharedPreferences.getInstance()).setBool(
        'aviso_ubicacion_segundo_plano_visto_$uid',
        true,
      );

  /// Globo "Valida tu identidad" del inicio del cliente.
  Future<bool> readIdentityHintShown(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(
        'aviso_validar_identidad_visto_$uid',
      ) ==
      true;

  Future<void> writeIdentityHintShown(String uid) async =>
      (await SharedPreferences.getInstance()).setBool(
        'aviso_validar_identidad_visto_$uid',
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

  /// Viaje en curso que dejó guardado una versión vieja de la app.
  Future<String?> readLegacyTrip({required bool asDriver}) async {
    final prefs = await SharedPreferences.getInstance();
    if (asDriver) return prefs.getString(_oldDriverTripKey);
    final explicit = prefs.getString(_oldClientTripKey) ?? '';
    if (explicit.isNotEmpty) return explicit;
    return prefs
        .getKeys()
        .where((key) => key.startsWith(_oldProgressPrefix))
        .map((key) => key.substring(_oldProgressPrefix.length))
        .firstOrNull;
  }

  /// Escribe solo lo que no es `null`.
  Future<void> write({String? role, bool? profileComplete}) async {
    final prefs = await SharedPreferences.getInstance();
    if (role != null) await prefs.setString(_roleKey, role);
    if (profileComplete != null) {
      await prefs.setBool(_profileCompleteKey, profileComplete);
    }
  }
}
