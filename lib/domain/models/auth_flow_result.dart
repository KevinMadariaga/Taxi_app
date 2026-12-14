import 'app_user.dart';

/// A dónde va el usuario después de iniciar sesión o al abrir la app.
enum AuthDestination {
  accountDisabled,
  adminHome,
  driverHome,
  completeProfile,
  clientHome,
}

/// Resultado de iniciar sesión: el destino y el perfil ya asegurado.
class AuthFlowResult {
  const AuthFlowResult({required this.destination, required this.user});

  final AuthDestination destination;
  final AppUser user;
}
