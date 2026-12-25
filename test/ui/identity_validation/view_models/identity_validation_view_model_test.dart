import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/ui/identity_validation/view_models/identity_validation_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_identity_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

const ownPhoto =
    'https://firebasestorage.googleapis.com/v0/b/x.appspot.com/o/'
    'usuarios%2Fu1%2Fperfil.jpg?alt=media&token=t';

AccountProfile account(String photoUrl) => AccountProfile(
  driver: const DriverProfile(id: 'u1'),
  firstName: 'Ana',
  lastName: 'Pérez',
  phone: '3001234567',
  email: 'ana@example.com',
  photoUrl: photoUrl,
);

void main() {
  late FakeDriverStatusRepository status;
  late FakeIdentityRepository identity;
  late FakeUserRepository users;
  late FakeSessionRepository session;
  late List<FrontPhoto?> shots;
  late int cameraOpened;
  late IdentityValidationViewModel vm;

  IdentityValidationViewModel build() => IdentityValidationViewModel(
    auth: FakeAuthRepository(currentUserId: 'u1'),
    status: status,
    identity: identity,
    users: users,
    session: session,
    takePhoto: () async {
      cameraOpened++;
      final next = shots.removeAt(0);
      return next;
    },
  );

  FrontPhoto face([int faces = 1]) =>
      (bytes: Uint8List.fromList([1, 2, 3]), faces: faces);

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    status = FakeDriverStatusRepository(
      status: const DriverStatus(consented: true),
    );
    identity = FakeIdentityRepository();
    users = FakeUserRepository()..account = account(ownPhoto);
    session = FakeSessionRepository();
    shots = [];
    cameraOpened = 0;
    vm = build()..start();
    await settle();
  });

  tearDown(() => vm.dispose());

  group('foto de perfil propia (RF-10)', () {
    test('solo la subida a usuarios/{uid}/ de Storage sirve', () {
      expect(isOwnStoragePhoto(ownPhoto, 'u1'), isTrue);
      for (final url in [
        '',
        'https://lh3.googleusercontent.com/a/foto',
        ownPhoto.replaceAll('u1', 'u2'),
        'https://x/o/usuarios%2Fu1%2F..%2Fu2%2Ff.jpg',
        'https://x/o/%E0%A4%A',
      ]) {
        expect(isOwnStoragePhoto(url, 'u1'), isFalse, reason: url);
      }
    });

    test('con la foto de Google pide subir una antes de la cámara', () async {
      users.account = account('https://lh3.googleusercontent.com/a/foto');
      final other = build()..start();
      await settle();
      expect(other.step, IdentityStep.profilePhoto);
      await other.capture.execute();
      expect(cameraOpened, 0);
      expect(identity.calls, isEmpty);

      users.account = account(ownPhoto);
      await other.reloadAccount();
      expect(other.step, IdentityStep.capture);
      other.dispose();
    });

    test('sin poder leer el perfil lo dice y deja reintentar', () async {
      users.account = null;
      final other = build()..start();
      await settle();
      expect(other.failed, isTrue);
      users.account = account(ownPhoto);
      other.retry();
      await settle();
      expect(other.failed, isFalse);
      expect(other.step, IdentityStep.capture);
      other.dispose();
    });
  });

  group('autorización (RF-8, RF-9)', () {
    test('sin autorizar no se abre la cámara', () async {
      status.emit(const DriverStatus());
      await settle();
      expect(vm.step, IdentityStep.consent);
      await vm.capture.execute();
      expect(cameraOpened, 0);
    });

    test('autorizar guarda la versión del texto, sin casilla, y sigue sin '
        'esperar al servidor (004 RF-12)', () async {
      status.emit(const DriverStatus());
      await settle();
      await vm.consent.execute();
      expect(identity.calls, ['consent:2026-12-24']);
      expect(identityConsentVersion, '2026-12-24');
      expect(vm.step, IdentityStep.capture);
    });

    test('autorizó en modo conductor sin fotos y pasa a cliente: no vuelve a '
        'pedir autorizar (004 RF-12, CA-31)', () async {
      vm.dispose();
      session.cached = const CachedSession(role: UserRole.driver);
      status.status = const DriverStatus(consented: true);
      vm = build()..start();
      await settle();
      expect(vm.isClient, isFalse);
      expect(vm.step, IdentityStep.capture);

      vm.dispose();
      session.cached = const CachedSession(role: UserRole.client);
      vm = build()..start();
      await settle();
      expect(vm.isClient, isTrue);
      expect(vm.step, isNot(IdentityStep.consent));
      expect(vm.step, IdentityStep.capture);
      expect(identity.calls, isEmpty);
    });

    test('sin rol guardado en el teléfono usa el de la cuenta', () async {
      status.emit(const DriverStatus(accountRole: AccountRole.client));
      await settle();
      expect(vm.isClient, isTrue);
    });

    test('si autorizar falla, sigue en la autorización con el error', () async {
      status.emit(const DriverStatus());
      await settle();
      identity.error = const NoConnectionException();
      await vm.consent.execute();
      expect(vm.consent.error, isTrue);
      expect(vm.step, IdentityStep.consent);
    });

    test('retirar la autorización borra las fotos tomadas y vuelve a pedirla '
        '(RF-37)', () async {
      shots = [face()];
      await vm.capture.execute();
      expect(vm.captures, hasLength(1));
      await vm.withdraw.execute();
      expect(identity.calls, ['withdraw']);
      expect(vm.captures, isEmpty);
      expect(vm.step, IdentityStep.consent);
    });
  });

  group('capturas (RF-11, RF-12, RF-14)', () {
    test('sin cara o con dos caras pide repetirla y no la guarda', () async {
      shots = [face(0), face(2)];
      await vm.capture.execute();
      expect(vm.captures, isEmpty);
      expect('${(vm.capture.result! as Error).error}', contains('No se ve'));
      await vm.capture.execute();
      expect(vm.captures, isEmpty);
      expect(
        '${(vm.capture.result! as Error).error}',
        contains('más de una cara'),
      );
      expect(identity.calls, isEmpty);
    });

    test('si el detector falla no bloquea: decide el administrador', () async {
      shots = [(bytes: Uint8List(1), faces: null)];
      await vm.capture.execute();
      expect(vm.captures, hasLength(1));
    });

    test('cancelar la cámara no guarda nada ni muestra error', () async {
      shots = [null];
      await vm.capture.execute();
      expect(vm.captures, isEmpty);
      expect(vm.capture.error, isFalse);
    });

    test('si la cámara falla lo explica y deja reintentar', () async {
      final failing = IdentityValidationViewModel(
        auth: FakeAuthRepository(currentUserId: 'u1'),
        status: status,
        identity: identity,
        users: users,
        session: session,
        takePhoto: () async => throw const AppException('Sin permiso'),
      )..start();
      await settle();
      await failing.capture.execute();
      expect('${(failing.capture.result! as Error).error}', 'Sin permiso');
      expect(failing.captures, isEmpty);
      failing.dispose();
    });

    test('tres fotos y no más; enviar manda las tres', () async {
      shots = [face(), face(), face(), face()];
      for (var i = 0; i < 4; i++) {
        await vm.capture.execute();
      }
      expect(cameraOpened, 3);
      expect(vm.captures, hasLength(3));
      await vm.submit.execute();
      expect(identity.submitted.single, hasLength(3));
      expect(vm.captures, isEmpty);
      expect(vm.step, IdentityStep.inReview);
    });

    test('con menos de tres fotos no se envía', () async {
      shots = [face()];
      await vm.capture.execute();
      await vm.submit.execute();
      expect(identity.calls, isEmpty);
    });

    test('sin red al enviar conserva las fotos para reintentar', () async {
      shots = [face(), face(), face()];
      for (var i = 0; i < 3; i++) {
        await vm.capture.execute();
      }
      identity.error = const NoConnectionException();
      await vm.submit.execute();
      expect(vm.submit.error, isTrue);
      expect(vm.captures, hasLength(3));
      expect(vm.step, IdentityStep.capture);

      identity.error = null;
      await vm.submit.execute();
      expect(identity.submitted, hasLength(1));
    });

    test('empezar de nuevo descarta las fotos', () async {
      shots = [face(), face()];
      await vm.capture.execute();
      await vm.capture.execute();
      vm.restart();
      expect(vm.captures, isEmpty);
    });

    test('cerrar a mitad no envía nada (CA-24)', () async {
      shots = [face(), face()];
      await vm.capture.execute();
      await vm.capture.execute();
      vm.dispose();
      vm = build();
      expect(identity.calls, isEmpty);
      expect(identity.submitted, isEmpty);
    });
  });

  group('estado (RF-13, RF-19, RF-21)', () {
    test('rechazada sigue en las capturas, con motivo e intentos', () async {
      status.emit(
        const DriverStatus(
          consented: true,
          identity: IdentityState.rejected,
          attemptsUsed: 2,
          lastRejection: IdentityRejection(
            byPhotos: true,
            reason: 'Foto oscura',
          ),
        ),
      );
      await settle();
      expect(vm.step, IdentityStep.capture);
      expect(vm.rejection?.reason, 'Foto oscura');
      expect(vm.attemptsLeft, 1);
    });

    test('en revisión, bloqueada y validada no ofrecen la cámara', () async {
      for (final (state, step) in [
        (IdentityState.inReview, IdentityStep.inReview),
        (IdentityState.blocked, IdentityStep.blocked),
        (IdentityState.verified, IdentityStep.verified),
      ]) {
        status.emit(DriverStatus(consented: true, identity: state));
        await settle();
        expect(vm.step, step);
        await vm.capture.execute();
        expect(cameraOpened, 0, reason: '$state');
      }
    });

    test('bloqueada no deja enviar aunque tenga fotos', () async {
      shots = [face(), face(), face()];
      for (var i = 0; i < 3; i++) {
        await vm.capture.execute();
      }
      status.emit(
        const DriverStatus(
          consented: true,
          identity: IdentityState.blocked,
          attemptsUsed: 3,
        ),
      );
      await settle();
      await vm.submit.execute();
      expect(identity.calls, isEmpty);
      expect(vm.attemptsLeft, 0);
    });

    test('tras enviar muestra "En revisión" aunque el servidor aún diga '
        'rechazada', () async {
      status.emit(
        const DriverStatus(consented: true, identity: IdentityState.rejected),
      );
      await settle();
      shots = [face(), face(), face()];
      for (var i = 0; i < 3; i++) {
        await vm.capture.execute();
      }
      await vm.submit.execute();
      expect(vm.step, IdentityStep.inReview);
      status.emit(
        const DriverStatus(consented: true, identity: IdentityState.verified),
      );
      await settle();
      expect(vm.step, IdentityStep.verified);
    });
  });
}
