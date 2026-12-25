/// Cuenta del administrador, para su pantalla de Configuración.
class AdminProfile {
  const AdminProfile({
    this.name = '',
    this.photoUrl = '',
    this.email = '',
    this.guild = '',
    this.notifyAllRequests = true,
  });

  final String name;
  final String photoUrl;
  final String email;
  final String guild;

  /// Avisarle cada solicitud nueva; si no, solo las que nadie acepta.
  final bool notifyAllRequests;
}
