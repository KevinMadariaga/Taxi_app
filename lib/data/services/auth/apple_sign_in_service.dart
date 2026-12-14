import 'package:firebase_auth/firebase_auth.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/utils/app_exception.dart';

import 'firebase_auth_service.dart';

/// Credencial de Apple más el nombre que Apple compartió.
///
/// Apple solo entrega el nombre la PRIMERA vez que el usuario autoriza la
/// app, y Firebase no lo copia a `displayName`: si no se usa ahora, se pierde.
class AppleCredential {
  const AppleCredential({required this.credential, this.fullName});

  final AuthCredential credential;
  final String? fullName;
}

/// Obtiene la credencial de Apple para Firebase.
class AppleSignInService {
  /// Devuelve `null` si el usuario cierra la hoja de Apple.
  Future<AppleCredential?> getCredential() async {
    try {
      final apple = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final fullName = [
        apple.givenName,
        apple.familyName,
      ].where((part) => (part ?? '').trim().isNotEmpty).join(' ').trim();
      return AppleCredential(
        credential: OAuthProvider('apple.com').credential(
          idToken: apple.identityToken,
          accessToken: apple.authorizationCode,
        ),
        fullName: fullName.isEmpty ? null : fullName,
      );
    } on SignInWithAppleAuthorizationException catch (e, st) {
      // Cerrar la hoja de Apple no es un error: mismo trato que Google.
      if (e.code == AuthorizationErrorCode.canceled) return null;
      ErrorReporter.report(e, st, reason: 'apple_sign_in_service');
      throw AppException(authErrorMessage(e, 'Apple'));
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'apple_sign_in_service');
      throw AppException(authErrorMessage(e, 'Apple'));
    }
  }
}
