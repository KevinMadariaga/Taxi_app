import 'package:firebase_auth/firebase_auth.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/network_error_helper.dart';
import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/utils/app_exception.dart';

/// Inicio de sesión en Firebase Auth con la credencial de cada proveedor.
///
/// Google y Apple solo obtienen la credencial; el login en Firebase y el
/// manejo de sus errores viven aquí, una sola vez.
class FirebaseAuthService {
  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  /// Uid de la sesión guardada en el dispositivo. Firebase Auth la conserva
  /// al cerrar y reabrir la app: no hace falta guardarla aparte.
  String? get currentUserId => _auth.currentUser?.uid;

  AuthIdentity? get currentIdentity {
    final user = _auth.currentUser;
    return user == null ? null : _identity(user);
  }

  static AuthIdentity _identity(User user) => AuthIdentity(
    uid: user.uid,
    displayName: user.displayName,
    email: user.email,
    phoneNumber: user.phoneNumber,
    photoUrl: user.photoURL,
  );

  Future<AuthIdentity> signInWithCredential(
    AuthCredential credential, {
    required String providerName,
  }) async {
    try {
      final user = (await _auth.signInWithCredential(credential)).user;
      if (user == null) {
        throw AppException(
          'No fue posible autenticar el usuario con $providerName.',
        );
      }
      return _identity(user);
    } on AppException {
      rethrow;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'firebase_auth_service');
      throw AppException(authErrorMessage(e, providerName));
    }
  }

  /// Firebase solo deja borrar la cuenta si entró hace menos de 5 minutos.
  bool get signedInRecently {
    final last = _auth.currentUser?.metadata.lastSignInTime;
    if (last == null) return false;
    final age = DateTime.now().difference(last);
    return !age.isNegative && age < const Duration(minutes: 4);
  }

  /// `google.com`, `apple.com`…
  Set<String> get providers => {
    for (final info in _auth.currentUser?.providerData ?? const <UserInfo>[])
      info.providerId,
  };

  Future<void> reauthenticate(
    AuthCredential credential, {
    required String providerName,
  }) async {
    try {
      await _auth.currentUser!.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw AppException(
        e.code == 'user-mismatch'
            ? 'Elige la misma cuenta de $providerName con la que entraste.'
            : authErrorMessage(e, providerName),
      );
    }
  }

  Future<void> deleteUser() => _auth.currentUser!.delete();

  /// Sincroniza `currentUser.displayName` con el nombre de `usuarios/{uid}`.
  ///
  /// Sin esto, `displayName` queda congelado con el nombre del proveedor y
  /// cualquier lector que caiga en ese respaldo (chat de soporte, perfil sin
  /// red, saludo del home) muestra el nombre de Gmail o Apple aunque el
  /// usuario lo haya editado. Nunca lanza: es cosmético y no debe romper un
  /// login ni un guardado de perfil.
  /// Cierra solo la sesión de Firebase Auth (sin limpiar token FCM ni caché).
  Future<void> signOut() => _auth.signOut();

  Future<void> updateDisplayName(String fullName) async {
    final name = fullName.trim();
    if (name.isEmpty) return;
    try {
      final user = _auth.currentUser;
      if (user == null || user.displayName == name) return;
      await user.updateDisplayName(name);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'firebase_auth_service');
    }
  }
}

/// Traduce un error técnico de inicio de sesión a un mensaje en español.
///
/// Lo comparten los services de Google, Apple y Firebase Auth: el texto crudo
/// de una excepción (códigos de Play Services, nombres de clase) nunca llega
/// a la UI.
String authErrorMessage(Object error, String providerName) {
  if (esErrorDeConexion(error)) {
    return const NoConnectionException().message;
  }
  if (error is FirebaseAuthException &&
      error.code == 'account-exists-with-different-credential') {
    return 'Ya existe una cuenta con este correo usando otro método de inicio de sesión.';
  }
  return 'No se pudo iniciar sesión con $providerName. Intenta de nuevo.';
}
