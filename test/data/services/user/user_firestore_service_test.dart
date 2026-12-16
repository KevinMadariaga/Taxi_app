// `UserFirestoreService` es el único punto que escribe `usuarios/{uid}` en el
// alta y al completar el perfil. Se prueba contra Firestore en memoria: lo
// que importa es lo que queda escrito y cómo se relee.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

const _uid = 'u1';

/// Repositorio de prueba que escribe de verdad con el service.
class _FirestoreUsers extends FakeUserRepository {
  _FirestoreUsers(this.service);

  final UserFirestoreService service;

  @override
  Future<Result<AppUser>> ensureClientProfile({
    required String uid,
    required String? displayName,
    required String? email,
  }) async => Result.ok(
    await service.ensureClientProfile(
      uid: uid,
      displayName: displayName,
      email: email,
    ),
  );
}

void main() {
  late FakeFirebaseFirestore db;
  late UserFirestoreService service;

  setUp(() {
    db = FakeFirebaseFirestore();
    service = UserFirestoreService(firestore: db);
  });

  Future<Map<String, dynamic>> doc() async =>
      (await db.doc('usuarios/$_uid').get()).data()!;

  group('ensureClientProfile', () {
    test(
      'cuenta nueva: se crea como cliente partiendo el displayName',
      () async {
        final user = await service.ensureClientProfile(
          uid: _uid,
          displayName: 'Juan Carlos Pérez',
          email: 'juan@example.com',
        );

        expect(user.firstName, 'Juan');
        expect(user.lastName, 'Carlos Pérez');
        final data = await doc();
        expect(data['rol'], 'cliente');
        expect(data['isProfileComplete'], false);
        expect(data['createdAt'], isNotNull);
      },
    );

    test('nombre ya editado: el displayName de Gmail se ignora', () async {
      await db.doc('usuarios/$_uid').set({
        'nombre': 'Juan',
        'apellido': 'Editado',
        'rol': 'cliente',
      });

      final user = await service.ensureClientProfile(
        uid: _uid,
        displayName: 'Gmail Default',
        email: 'gmail@example.com',
      );

      expect(user.fullName, 'Juan Editado');
      expect((await doc())['nombre'], 'Juan');
    });

    // Carrera: PushService guardó el token antes que el perfil.
    test(
      'doc con solo el token FCM: alta nueva que conserva el token',
      () async {
        await db.doc('usuarios/$_uid').set({'fcmToken': 'token-1'});

        await service.ensureClientProfile(
          uid: _uid,
          displayName: 'Ana López',
          email: 'ana@example.com',
        );

        final data = await doc();
        expect(data['rol'], 'cliente');
        expect(data['nombre'], 'Ana');
        expect(data['fcmToken'], 'token-1');
      },
    );

    test(
      'cuenta vieja sin rol pero con teléfono y foto: NO se reescribe',
      () async {
        await db.doc('usuarios/$_uid').set({
          'nombre': 'Rosa',
          'telefono': '3001234567',
          'foto': 'https://foto',
          'isProfileComplete': true,
        });

        await service.ensureClientProfile(
          uid: _uid,
          displayName: 'Otro Nombre',
          email: 'rosa@example.com',
        );

        final data = await doc();
        expect(data['telefono'], '3001234567');
        expect(data['isProfileComplete'], true);
        expect(data['nombre'], 'Rosa');
      },
    );

    test('nombre vacío de un alta previa fallida: se completa', () async {
      await db.doc('usuarios/$_uid').set({
        'nombre': '',
        'apellido': '',
        'rol': 'cliente',
      });

      final user = await service.ensureClientProfile(
        uid: _uid,
        displayName: 'Ana López',
        email: null,
      );

      expect(user.fullName, 'Ana López');
    });

    test(
      'admin dado de alta a mano NO pierde su rol en el primer login',
      () async {
        await db.doc('usuarios/$_uid').set({'rol': 'administrador'});

        final user = await service.ensureClientProfile(
          uid: _uid,
          displayName: 'Admin Uno',
          email: 'admin@example.com',
        );

        expect(user.role, UserRole.admin);
        expect((await doc())['rol'], 'administrador');
      },
    );
  });

  group('fromMap', () {
    test('rol: rol > role > tipoUsuario, con alias de admin', () {
      expect(
        UserFirestoreService.parseRole({
          'rol': 'cliente',
          'tipoUsuario': 'conductor',
        }),
        UserRole.client,
      );
      expect(UserFirestoreService.parseRole({'role': 'admin'}), UserRole.admin);
      expect(
        UserFirestoreService.parseRole({'tipoUsuario': 'conductor'}),
        UserRole.driver,
      );
      expect(UserFirestoreService.parseRole({}), UserRole.client);
      // Igual que el arranque legacy: `rol` vacío o desconocido cae a
      // `tipoUsuario`; `rol` válido siempre gana.
      expect(
        UserFirestoreService.parseRole({'rol': '', 'tipoUsuario': 'conductor'}),
        UserRole.driver,
      );
      expect(
        UserFirestoreService.parseRole({
          'rol': 'xyz',
          'tipoUsuario': 'conductor',
        }),
        UserRole.driver,
      );
      expect(UserFirestoreService.parseRole({'rol': 'Admin'}), UserRole.admin);
    });

    test('lee foto de `fotoUrl` o `foto`, y `deshabilitado`', () {
      final user = UserFirestoreService.fromMap('x', {
        'foto': 'https://f',
        'deshabilitado': true,
      });
      expect(user.photoUrl, 'https://f');
      expect(user.isDisabled, isTrue);
    });

    test('hasProfile: el doc con solo fcmToken no es un perfil', () {
      expect(UserFirestoreService.hasProfile({'fcmToken': 't'}), isFalse);
      expect(UserFirestoreService.hasProfile({'telefono': '300'}), isTrue);
    });
  });

  group('flujo de registro (SignInUseCase + Firestore real)', () {
    late SignInUseCase signIn;

    setUp(() {
      signIn = SignInUseCase(
        auth: FakeAuthRepository(),
        users: _FirestoreUsers(service),
        session: FakeSessionRepository(),
      );
    });

    Future<AuthDestination> login() async =>
        ((await signIn(SignInProvider.google)) as Ok<AuthFlowResult>)
            .value
            .destination;

    test('alta nueva → completar perfil; sin completarlo sigue ahí', () async {
      expect(await login(), AuthDestination.completeProfile);
      expect(await login(), AuthDestination.completeProfile);
    });

    test('perfil completado: el re-login va al home sin pisar datos', () async {
      await login();
      await service.completeClientProfile(
        uid: _uid,
        firstName: 'Laura',
        lastName: 'Gómez',
        phone: '3001234567',
        photoUrl: 'https://x/foto.webp',
      );

      final data = await doc();
      expect(data['isProfileComplete'], true);
      expect(data['foto'], 'https://x/foto.webp');
      expect(data.containsKey('fotoUrl'), isFalse);

      expect(await login(), AuthDestination.clientHome);
      expect((await doc())['nombre'], 'Laura');
    });

    test('marcado completo pero sin foto vuelve a completar perfil', () async {
      await db.doc('usuarios/$_uid').set({
        'nombre': 'Laura',
        'rol': 'cliente',
        'isProfileComplete': true,
        'foto': '',
      });
      expect(await login(), AuthDestination.completeProfile);
    });
  });

  test(
    'updateLocation escribe usuarios/{uid}.ubicacion sin pisar el perfil',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('usuarios').doc(_uid).set({'nombre': 'Ana'});

      await UserFirestoreService(
        firestore: db,
      ).updateLocation(_uid, const Coordinates(4.6, -74.08));

      final data = (await db.collection('usuarios').doc(_uid).get()).data()!;
      expect(data['nombre'], 'Ana');
      expect(data['ubicacion']['lat'], 4.6);
      expect(data['ubicacion']['lng'], -74.08);
      expect(data['ubicacion'], contains('lastUpdated'));
    },
  );
}
