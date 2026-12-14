/// Identidad que entrega el proveedor (Google o Apple) tras iniciar sesión en
/// Firebase Auth.
///
/// No es el perfil: el perfil vive en `usuarios/{uid}` (ver `AppUser`).
class AuthIdentity {
  const AuthIdentity({
    required this.uid,
    this.displayName,
    this.email,
    this.phoneNumber,
    this.photoUrl,
  });

  final String uid;
  final String? displayName;
  final String? email;
  final String? phoneNumber;
  final String? photoUrl;

  AuthIdentity copyWith({String? displayName}) => AuthIdentity(
    uid: uid,
    displayName: displayName ?? this.displayName,
    email: email,
    phoneNumber: phoneNumber,
    photoUrl: photoUrl,
  );
}
