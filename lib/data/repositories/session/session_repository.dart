import 'package:taxi_app/domain/models/app_user.dart';

/// Último estado conocido de la sesión en este dispositivo.
class CachedSession {
  const CachedSession({this.role, this.profileComplete});

  final UserRole? role;
  final bool? profileComplete;
}

/// Lo que se recuerda del usuario entre aperturas de la app.
///
/// La sesión de Firebase Auth en sí la guarda Firebase; esto es el respaldo
/// para abrir sin red y el vínculo del token FCM con el usuario.
abstract class SessionRepository {
  /// Tras iniciar sesión o completar el perfil: guarda rol, perfil y uid y
  /// vincula el token FCM al usuario. Nunca falla: no debe romper un login.
  Future<void> save(AppUser user);

  Future<CachedSession> read();

  /// Actualiza la caché con lo confirmado al abrir la app.
  /// [profileComplete] `null` = no se pudo confirmar, no se pisa.
  Future<void> remember({required UserRole role, bool? profileComplete});

  /// Nombre del usuario guardado en el teléfono (se muestra al instante
  /// mientras llega el de Firestore). `null` si no hay.
  Future<String?> cachedName();

  /// Cambios del nombre guardado (p. ej. al editarlo en el perfil).
  Stream<String> get cachedNameChanges;

  /// Guarda el nombre confirmado en Firestore. Nunca falla.
  Future<void> cacheName(String name);

  /// `true` solo la primera vez para este usuario en este teléfono (y la
  /// marca como vista). Si falla, `false`: mejor no mostrarla que repetirla.
  Future<bool> takeFirstWelcome(String uid);

  /// Igual que [takeFirstWelcome], para el globo de medios de pago del
  /// conductor.
  Future<bool> takePaymentsHint(String uid);

  /// Igual, para explicarle la ubicación en segundo plano al conectarse.
  Future<bool> takeBackgroundNotice(String uid);

  /// Igual, para el globo "Valida tu identidad" del cliente.
  Future<bool> takeIdentityHint(String uid);

  /// `true` como máximo una vez al día en este teléfono (y lo anota). Si
  /// falla, `false`.
  Future<bool> takePickupHint();

  /// Hay un viaje o una búsqueda andando. Si no se pudo saber, `true`: es
  /// peor sacar a alguien de su viaje que no atenderle un atajo.
  Future<bool> hasActiveTrip();

  /// Solicitud en búsqueda: si la app se cierra a la fuerza, se cancela sola
  /// (lo lee `TaskRemovedWatcherService`, en Android). Nunca falla.
  Future<void> rememberActiveTrip(String requestId);

  /// Cierra la sesión por completo: token FCM, caché, rastreo y Auth. Navegar
  /// ANTES de llamarlo: con las pantallas montadas, sus escuchas de Firestore
  /// fallan por falta de permiso.
  /// Nunca falla: si un paso no se puede, sigue con los demás.
  Future<void> logout();

  /// Borra lo que dejó en el teléfono una sesión ya cerrada. Nunca falla.
  Future<void> clearLocal();

  /// Olvida la solicitud activa y su pantalla. Nunca falla.
  Future<void> forgetActiveTrip();
}
