import 'app_user.dart';

/// Perfil leído al abrir la app, indicando si lo confirmó el servidor.
///
/// Sin red, Firestore puede responder desde una caché vacía SIN lanzar error
/// (por ejemplo en iOS, donde la sesión de Auth sobrevive a una reinstalación
/// pero la caché de Firestore no). Sin [confirmedByServer], "no hay doc en
/// caché" se confundía con "el usuario no tiene perfil" y lo mandaba a
/// completarlo.
class UserSnapshot {
  const UserSnapshot({required this.user, required this.confirmedByServer});

  final AppUser? user;
  final bool confirmedByServer;
}
