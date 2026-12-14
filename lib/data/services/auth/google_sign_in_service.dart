import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/utils/app_exception.dart';

import 'firebase_auth_service.dart';

/// Obtiene la credencial de Google para Firebase (`google_sign_in` 6.x).
class GoogleSignInService {
  GoogleSignInService({GoogleSignIn? googleSignIn})
    : _googleSignIn = googleSignIn ?? GoogleSignIn();

  final GoogleSignIn _googleSignIn;

  /// Devuelve `null` si el usuario cancela el selector de cuentas.
  Future<AuthCredential?> getCredential() async {
    // Cerrar la sesión previa de Google obliga a mostrar el selector de
    // cuentas: sin esto, el usuario no puede elegir otra cuenta.
    if (_googleSignIn.currentUser != null) {
      try {
        await _googleSignIn.signOut();
      } catch (e, st) {
        ErrorReporter.report(e, st, reason: 'google_sign_in_service');
      }
    }

    try {
      final account = await _googleSignIn.signIn();
      if (account == null) return null;
      final auth = await account.authentication;
      return GoogleAuthProvider.credential(
        accessToken: auth.accessToken,
        idToken: auth.idToken,
      );
    } catch (e, st) {
      // En algunos Android cancelar no devuelve null: lanza
      // `PlatformException(sign_in_canceled)`. Cancelar no es un error: no se
      // reporta a Crashlytics ni se muestra en rojo.
      if (_isUserCancellation(e)) return null;
      ErrorReporter.report(e, st, reason: 'google_sign_in_service');
      throw AppException(authErrorMessage(e, 'Google'));
    }
  }

  static bool _isUserCancellation(Object error) {
    if (error is! PlatformException) return false;
    final code = error.code.toLowerCase();
    return code.contains('canceled') || code.contains('cancelled');
  }
}
