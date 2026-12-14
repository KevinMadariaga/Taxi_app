import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_session_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeSessionRepository session;
  late SignInUseCase signIn;

  setUp(() {
    auth = FakeAuthRepository();
    users = FakeUserRepository();
    session = FakeSessionRepository();
    signIn = SignInUseCase(auth: auth, users: users, session: session);
  });

  AuthFlowResult ok(Result<AuthFlowResult> r) =>
      (r as Ok<AuthFlowResult>).value;

  test('cuenta nueva: se crea como cliente y va a completar perfil', () async {
    final result = ok(await signIn(SignInProvider.google));

    expect(result.destination, AuthDestination.completeProfile);
    expect(result.user.role, UserRole.client);
    expect(session.saved.single.id, 'u1');
  });

  test('usuario ya registrado con nombre editado: va al home y sincroniza Auth '
      'con el nombre GUARDADO, no con el de Gmail', () async {
    users.user = fakeAppUser(firstName: 'Juan', lastName: 'Editado');

    final result = ok(await signIn(SignInProvider.google));

    expect(result.destination, AuthDestination.clientHome);
    expect(auth.syncedNames, ['Juan Editado']);
  });

  test(
    'cancelar: devuelve AuthCancelledException y no toca el perfil',
    () async {
      auth.signInResult = const Result.error(AuthCancelledException('apple'));

      final result = await signIn(SignInProvider.apple);

      expect((result as Error).error, isA<AuthCancelledException>());
      expect(users.user, isNull);
      expect(session.saved, isEmpty);
    },
  );

  test('error al asegurar el perfil: no guarda sesión', () async {
    users.ensureResult = const Result.error(NoConnectionException());

    final result = await signIn(SignInProvider.google);

    expect((result as Error).error, isA<NoConnectionException>());
    expect(session.saved, isEmpty);
  });

  group('destinationFor: deshabilitado → rol → perfil', () {
    test('cuenta deshabilitada gana sobre todo', () {
      expect(
        SignInUseCase.destinationFor(
          fakeAppUser(role: UserRole.admin, isDisabled: true),
        ),
        AuthDestination.accountDisabled,
      );
    });

    test('admin sin perfil completo va al panel, no a completar perfil', () {
      expect(
        SignInUseCase.destinationFor(
          fakeAppUser(role: UserRole.admin, isProfileComplete: false),
        ),
        AuthDestination.adminHome,
      );
    });

    test('conductor va a su inicio', () {
      expect(
        SignInUseCase.destinationFor(fakeAppUser(role: UserRole.driver)),
        AuthDestination.driverHome,
      );
    });

    test('cliente marcado completo pero sin foto completa perfil', () {
      expect(
        SignInUseCase.destinationFor(fakeAppUser(photoUrl: '')),
        AuthDestination.completeProfile,
      );
    });

    test('cliente completo va al home', () {
      expect(
        SignInUseCase.destinationFor(fakeAppUser()),
        AuthDestination.clientHome,
      );
    });
  });
}
