import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/utils/result.dart';

/// Inicia sesión con Google o Apple, asegura el perfil en `usuarios/{uid}`
/// (lo crea como cliente si es nuevo), recuerda la sesión en el dispositivo y
/// decide a qué pantalla entra el usuario.
///
/// Mismo flujo para los dos proveedores: antes estaba copiado en dos casos de
/// uso y la decisión de rol vivía en la vista del login.
class SignInUseCase {
  SignInUseCase({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
  }) : _auth = auth,
       _users = users,
       _session = session;

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;

  Future<Result<AuthFlowResult>> call(SignInProvider provider) async {
    final AuthIdentity identity;
    switch (await _auth.signIn(provider)) {
      case Ok(:final value):
        identity = value;
      case Error(:final error):
        return Result.error(error); // incluye AuthCancelledException
    }

    final AppUser user;
    switch (await _users.ensureClientProfile(
      uid: identity.uid,
      displayName: identity.displayName,
      email: identity.email,
    )) {
      case Ok(:final value):
        user = value;
      case Error(:final error):
        return Result.error(error);
    }

    // El nombre guardado en Firestore manda sobre el del proveedor: si el
    // usuario ya lo había editado, corrige el `displayName` de Auth.
    await _auth.syncDisplayName(user.fullName);

    // Recordar rol y perfil en el dispositivo: al reabrir la app sin red, el
    // usuario entra a su pantalla en vez de quedar en el login.
    await _session.save(user);

    return Result.ok(
      AuthFlowResult(destination: destinationFor(user), user: user),
    );
  }

  /// Única regla de "a dónde entra el usuario".
  ///
  /// La deshabilitación y el rol van ANTES que el perfil: un admin creado a
  /// mano en consola tiene `isProfileComplete` en false y antes quedaba
  /// atrapado en "completar perfil". Solo un cliente completa perfil.
  static AuthDestination destinationFor(AppUser user) {
    if (user.isDisabled) return AuthDestination.accountDisabled;
    return switch (user.role) {
      UserRole.admin => AuthDestination.adminHome,
      UserRole.driver => AuthDestination.driverHome,
      UserRole.client when !user.hasCompleteProfile =>
        AuthDestination.completeProfile,
      UserRole.client => AuthDestination.clientHome,
    };
  }
}
