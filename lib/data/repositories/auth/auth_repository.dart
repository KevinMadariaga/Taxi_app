import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/utils/result.dart';

/// Proveedores con los que el cliente inicia sesión.
enum SignInProvider { google, apple }

/// Sesión en Firebase Auth.
///
/// El perfil (`usuarios/{uid}`) es de `UserRepository`; lo que se recuerda en
/// el dispositivo, de `SessionRepository`.
abstract class AuthRepository {
  /// Uid de la sesión persistida, o `null` si no hay sesión.
  String? get currentUserId;

  /// Lo que sabe Auth del usuario: respaldo de lo que falte en su perfil.
  AuthIdentity? get currentIdentity;

  /// Inicia sesión con [provider]. Si el usuario cancela, devuelve
  /// `Error(AuthCancelledException)`: la UI no debe mostrarlo como error.
  Future<Result<AuthIdentity>> signIn(SignInProvider provider);

  /// Cierra la sesión de Firebase Auth. El cierre de sesión completo (token
  /// FCM, caché, rastreo en segundo plano) sigue en `AuthService.logout`.
  Future<Result<void>> signOut();

  /// Confirma que es la persona dueña de la cuenta, paso previo a eliminarla.
  /// Si entró hace poco no pide nada; si no, vuelve a entrar con Google o
  /// Apple. Canceló = `Error(AuthCancelledException)`.
  Future<Result<void>> confirmIdentity();

  /// Elimina la cuenta de Firebase Auth. Antes, [confirmIdentity].
  Future<Result<void>> deleteAccount();

  /// Copia el nombre de `usuarios/{uid}` al `displayName` de Auth. Nunca falla.
  Future<void> syncDisplayName(String fullName);
}
