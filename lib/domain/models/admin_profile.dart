/// Cuenta del administrador, para su pantalla de Configuración.
class AdminProfile {
  const AdminProfile({
    this.name = '',
    this.photoUrl = '',
    this.email = '',
    this.guild = '',
  });

  final String name;
  final String photoUrl;
  final String email;
  final String guild;
}
