import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/auth_identity.dart';
import 'package:taxi_app/utils/result.dart';

/// [AuthRepository] en memoria con respuesta configurable.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({this.currentUserId, Result<AuthIdentity>? signInResult})
    : signInResult =
          signInResult ??
          const Result.ok(
            AuthIdentity(
              uid: 'u1',
              displayName: 'Gmail Default',
              email: 'gmail-default@example.com',
            ),
          );

  @override
  String? currentUserId;

  Result<AuthIdentity> signInResult;

  /// Nombres que se copiaron al `displayName` de Auth, en orden.
  final List<String> syncedNames = [];

  @override
  Future<Result<AuthIdentity>> signIn(SignInProvider provider) async =>
      signInResult;

  bool signedOut = false;

  @override
  Future<Result<void>> signOut() async {
    signedOut = true;
    currentUserId = null;
    return const Result.ok(null);
  }

  @override
  Future<void> syncDisplayName(String fullName) async =>
      syncedNames.add(fullName);
}
