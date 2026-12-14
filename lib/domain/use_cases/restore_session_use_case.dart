import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/startup_session.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// Al abrir la app: ¿hay sesión? ¿A qué pantalla va el usuario?
///
/// El rol y el perfil SIEMPRE se confirman con Firestore cuando hay red (el
/// rol pudo cambiar desde el último login). La caché local es solo el
/// respaldo sin red: mejor eso que dejar en el login a alguien ya
/// autenticado.
class RestoreSessionUseCase {
  RestoreSessionUseCase({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
  }) : _auth = auth,
       _users = users,
       _session = session;

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;

  Future<StartupSession> call() async {
    final uid = _auth.currentUserId;
    if (uid == null) return const StartupSession.signedOut();

    switch (await _users.getUserForStartup(uid)) {
      case Ok(value: final snapshot):
        return _fromServer(snapshot.user, snapshot.confirmedByServer);
      case Error(:final error):
        return _fromCache(isConnectionError: error is NoConnectionException);
    }
  }

  Future<StartupSession> _fromServer(AppUser? user, bool confirmed) async {
    // Sin doc = alta que falló a medias tras iniciar sesión: perfil
    // incompleto de un cliente.
    final role = user?.role ?? UserRole.client;

    // Se guarda el rol real. El perfil solo si lo confirmó el servidor: una
    // caché vacía no debe pisar un "completo" real.
    await _session.remember(
      role: role,
      profileComplete: confirmed ? (user?.hasCompleteProfile ?? false) : null,
    );

    if (user != null) {
      return StartupSession(
        destination: SignInUseCase.destinationFor(user),
        role: role,
        user: user,
      );
    }
    // Sin doc solo se manda a completar perfil si el servidor lo confirmó: un
    // doc ausente solo en caché puede ser un usuario ya registrado en un
    // dispositivo que nunca lo cacheó.
    return StartupSession(
      destination: confirmed
          ? AuthDestination.completeProfile
          : AuthDestination.clientHome,
      role: role,
    );
  }

  Future<StartupSession> _fromCache({required bool isConnectionError}) async {
    final cached = await _session.read();
    final role = cached.role ?? UserRole.client;
    // Sin red solo se manda a completar perfil si la caché SABE que está
    // incompleto (`false`, lo guarda el login y cada arranque con red):
    // vacía (`null`) puede ser un usuario que lo completó hace tiempo en
    // otra versión. Antes, sin red, un cliente a mitad del registro entraba
    // al inicio sin nombre, teléfono ni foto. Con otros errores (permisos,
    // Firestore caído) se mantiene el criterio defensivo: solo `true` pasa.
    final needsProfile =
        role == UserRole.client &&
        (isConnectionError
            ? cached.profileComplete == false
            : cached.profileComplete != true);
    return StartupSession(
      destination: needsProfile
          ? AuthDestination.completeProfile
          : _homeFor(role),
      role: role,
    );
  }

  static AuthDestination _homeFor(UserRole role) => switch (role) {
    UserRole.admin => AuthDestination.adminHome,
    UserRole.driver => AuthDestination.driverHome,
    UserRole.client => AuthDestination.clientHome,
  };
}
