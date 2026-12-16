import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/auth/apple_sign_in_service.dart';
import 'package:taxi_app/data/services/auth/firebase_auth_service.dart';
import 'package:taxi_app/data/services/auth/google_sign_in_service.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'auth_repository.dart';

class AuthRepositoryFirebase implements AuthRepository {
  AuthRepositoryFirebase({
    required FirebaseAuthService firebaseAuth,
    required GoogleSignInService google,
    required AppleSignInService apple,
  }) : _firebaseAuth = firebaseAuth,
       _google = google,
       _apple = apple;

  final FirebaseAuthService _firebaseAuth;
  final GoogleSignInService _google;
  final AppleSignInService _apple;

  @override
  String? get currentUserId => _firebaseAuth.currentUserId;

  @override
  AuthIdentity? get currentIdentity => _firebaseAuth.currentIdentity;

  @override
  Future<Result<AuthIdentity>> signIn(SignInProvider provider) async {
    try {
      return switch (provider) {
        SignInProvider.google => await _signInWithGoogle(),
        SignInProvider.apple => await _signInWithApple(),
      };
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  Future<Result<AuthIdentity>> _signInWithGoogle() async {
    final credential = await _google.getCredential();
    if (credential == null) {
      return const Result.error(AuthCancelledException('google'));
    }
    return Result.ok(
      await _firebaseAuth.signInWithCredential(
        credential,
        providerName: 'Google',
      ),
    );
  }

  Future<Result<AuthIdentity>> _signInWithApple() async {
    final apple = await _apple.getCredential();
    if (apple == null) {
      return const Result.error(AuthCancelledException('apple'));
    }
    var identity = await _firebaseAuth.signInWithCredential(
      apple.credential,
      providerName: 'Apple',
    );
    // Apple solo entrega el nombre la primera vez: se usa ya (directriz 4 de
    // Apple) en vez de volver a pedirlo.
    final appleName = apple.fullName;
    if ((identity.displayName ?? '').trim().isEmpty && appleName != null) {
      await _firebaseAuth.updateDisplayName(appleName);
      identity = identity.copyWith(displayName: appleName);
    }
    return Result.ok(identity);
  }

  @override
  Future<Result<void>> signOut() async {
    try {
      await _firebaseAuth.signOut();
      return const Result.ok(null);
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  @override
  Future<Result<void>> confirmIdentity() async {
    if (_firebaseAuth.signedInRecently) return const Result.ok(null);
    final providers = _firebaseAuth.providers;
    try {
      if (providers.contains('google.com')) {
        final credential = await _google.getCredential();
        if (credential == null) {
          return const Result.error(AuthCancelledException('google'));
        }
        await _firebaseAuth.reauthenticate(credential, providerName: 'Google');
      } else if (providers.contains('apple.com')) {
        final apple = await _apple.getCredential();
        if (apple == null) {
          return const Result.error(AuthCancelledException('apple'));
        }
        await _firebaseAuth.reauthenticate(
          apple.credential,
          providerName: 'Apple',
        );
      } else {
        return const Result.error(
          AppException(
            'Por seguridad, cierra sesión, vuelve a entrar y elimina la '
            'cuenta enseguida.',
          ),
        );
      }
      return const Result.ok(null);
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  @override
  Future<Result<void>> deleteAccount() async {
    try {
      await _firebaseAuth.deleteUser();
      return const Result.ok(null);
    } on Exception catch (e, st) {
      ErrorReporter.report(e, st, reason: 'auth_repository: eliminar cuenta');
      return Result.error(e);
    }
  }

  @override
  Future<void> syncDisplayName(String fullName) =>
      _firebaseAuth.updateDisplayName(fullName);
}
