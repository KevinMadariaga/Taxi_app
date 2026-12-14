import 'app_user.dart';
import 'auth_flow_result.dart';

/// Resultado de restaurar la sesión al abrir la app.
class StartupSession {
  const StartupSession({this.destination, this.role, this.user});

  /// Sin sesión guardada: va a la pantalla de login.
  const StartupSession.signedOut() : this();

  final AuthDestination? destination;

  /// Rol con el que se restaura un viaje activo. Sin red viene de la caché.
  final UserRole? role;

  /// Perfil, si se pudo leer (sirve para prellenar "completar perfil").
  final AppUser? user;

  bool get isSignedIn => destination != null;
}
