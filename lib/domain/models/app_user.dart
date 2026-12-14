/// Rol del usuario.
///
/// [value] es el texto que se guarda en Firestore (`usuarios/{uid}.rol`) y en
/// la caché local (`user_role`). NO cambia: lo leen las reglas de seguridad,
/// las Cloud Functions y las apps ya instaladas.
enum UserRole {
  client('cliente'),
  driver('conductor'),
  admin('administrador');

  const UserRole(this.value);

  final String value;

  /// Acepta los alias históricos (`admin` y `administrador`). Cualquier otro
  /// valor, o ninguno, es cliente.
  static UserRole fromValue(String? raw) => switch (raw?.trim().toLowerCase()) {
    'conductor' => UserRole.driver,
    'admin' || 'administrador' => UserRole.admin,
    _ => UserRole.client,
  };
}

/// Perfil de `usuarios/{uid}`, que comparten cliente, conductor y admin.
class AppUser {
  const AppUser({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.photoUrl,
    required this.role,
    required this.isProfileComplete,
    required this.isDisabled,
    required this.createdAt,
    this.email,
  });

  final String id;
  final String firstName;
  final String lastName;
  final String phone;
  final String photoUrl;
  final UserRole role;
  final String? email;
  final bool isProfileComplete;

  /// `usuarios/{uid}.deshabilitado`: lo activa un admin. Solo bloquea la
  /// navegación en la app, no es una barrera de seguridad.
  final bool isDisabled;
  final DateTime createdAt;

  String get fullName => '$firstName $lastName'.trim();

  /// Criterio único de "ya puede entrar al home": la bandera Y la foto.
  /// Cuentas viejas o editadas desde el panel admin pueden tener
  /// `isProfileComplete: true` sin foto.
  bool get hasCompleteProfile =>
      isProfileComplete && photoUrl.trim().isNotEmpty;
}
