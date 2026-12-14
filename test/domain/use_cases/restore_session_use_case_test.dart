import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/domain/use_cases/restore_session_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_session_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

/// Sesión persistente: al reabrir la app el usuario logueado entra a su
/// pantalla, con red (Firestore manda) o sin red (caché local).
void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeSessionRepository session;
  late RestoreSessionUseCase restore;

  setUp(() {
    auth = FakeAuthRepository(currentUserId: 'u1');
    users = FakeUserRepository();
    session = FakeSessionRepository();
    restore = RestoreSessionUseCase(auth: auth, users: users, session: session);
  });

  test('sin sesión guardada: va al login', () async {
    auth.currentUserId = null;
    expect((await restore()).isSignedIn, isFalse);
  });

  group('con red', () {
    test('cliente completo: home, y la caché queda al día', () async {
      users.user = fakeAppUser();

      final s = await restore();

      expect(s.destination, AuthDestination.clientHome);
      expect(session.cached.role, UserRole.client);
      expect(session.cached.profileComplete, isTrue);
    });

    test(
      'cerró la app a mitad del registro: vuelve a completar perfil',
      () async {
        users.user = fakeAppUser(photoUrl: '', isProfileComplete: false);
        expect((await restore()).destination, AuthDestination.completeProfile);
      },
    );

    test('el rol se confirma con Firestore, no con la caché', () async {
      session.cached = const CachedSession(role: UserRole.client);
      users.user = fakeAppUser(role: UserRole.driver);

      final s = await restore();

      expect(s.destination, AuthDestination.driverHome);
      expect(session.cached.role, UserRole.driver);
    });

    test('cuenta deshabilitada: bloqueo', () async {
      users.user = fakeAppUser(isDisabled: true);
      expect((await restore()).destination, AuthDestination.accountDisabled);
    });

    test('sin doc confirmado por el servidor: completar perfil', () async {
      users.startupResult = const Result.ok(
        UserSnapshot(user: null, confirmedByServer: true),
      );
      expect((await restore()).destination, AuthDestination.completeProfile);
    });

    test(
      'sin doc solo en caché (iOS tras reinstalar): NO manda a completar perfil '
      'ni pisa el perfil completo guardado',
      () async {
        session.cached = const CachedSession(profileComplete: true);
        users.startupResult = const Result.ok(
          UserSnapshot(user: null, confirmedByServer: false),
        );

        expect((await restore()).destination, AuthDestination.clientHome);
        expect(session.cached.profileComplete, isTrue);
      },
    );
  });

  group('sin red (caché local)', () {
    setUp(() {
      users.startupResult = const Result.error(NoConnectionException());
    });

    test('admin entra a su panel', () async {
      session.cached = const CachedSession(role: UserRole.admin);
      expect((await restore()).destination, AuthDestination.adminHome);
    });

    test('cliente que dejó el registro a medias (caché: incompleto): vuelve a '
        'completar perfil aunque no haya red', () async {
      session.cached = const CachedSession(
        role: UserRole.client,
        profileComplete: false,
      );
      expect((await restore()).destination, AuthDestination.completeProfile);
    });

    test(
      'cliente sin perfil confirmado en caché: entra al home (no se lo manda '
      'a completar perfil solo por falta de red)',
      () async {
        session.cached = const CachedSession(role: UserRole.client);
        expect((await restore()).destination, AuthDestination.clientHome);
      },
    );
  });

  test('otro error (permisos, Firestore caído) y caché sin perfil completo: '
      'completar perfil', () async {
    users.startupResult = const Result.error(AppException('permiso'));
    session.cached = const CachedSession(role: UserRole.client);
    expect((await restore()).destination, AuthDestination.completeProfile);
  });
}
