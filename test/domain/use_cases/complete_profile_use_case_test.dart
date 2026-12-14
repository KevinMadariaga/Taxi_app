import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/use_cases/complete_profile_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_session_repository.dart';
import '../../../testing/fakes/fake_user_repository.dart';

/// Guard de foto obligatoria: ni Google ni Apple guardan foto en el alta, así
/// que `usuarios/{uid}.foto` nace vacío. Sin este guard se podía marcar
/// `isProfileComplete: true` con la foto en blanco.
void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeSessionRepository session;
  late CompleteProfileUseCase completeProfile;

  setUp(() {
    auth = FakeAuthRepository();
    users = FakeUserRepository();
    session = FakeSessionRepository();
    completeProfile = CompleteProfileUseCase(
      auth: auth,
      users: users,
      session: session,
    );
  });

  CompleteProfileParams params({File? photo}) => CompleteProfileParams(
    uid: 'u1',
    firstName: 'Ana',
    lastName: 'Pérez',
    phone: '3001234567',
    photo: photo,
  );

  test('sin foto nueva ni previa: error y NO guarda el perfil', () async {
    final result = await completeProfile(params());

    expect((result as Error).error, isA<AppException>());
    expect(users.completeCalled, isFalse);
    expect(session.saved, isEmpty);
  });

  test(
    'con foto nueva: completa, sincroniza el nombre y guarda la sesión',
    () async {
      final result = await completeProfile(params(photo: File('foto.jpg')));

      final user = (result as Ok<AppUser>).value;
      expect(user.photoUrl, 'https://example.com/nueva-foto.webp');
      expect(user.hasCompleteProfile, isTrue);
      expect(auth.syncedNames, ['Ana Pérez']);
      expect(session.saved.single.hasCompleteProfile, isTrue);
    },
  );

  test('sin foto nueva pero CON foto previa: completa (quien ya la tenía no '
      'queda encerrado sin cámara)', () async {
    users.user = fakeAppUser(
      photoUrl: 'https://example.com/foto-previa.webp',
      isProfileComplete: false,
    );

    final result = await completeProfile(params());

    expect(
      (result as Ok<AppUser>).value.photoUrl,
      'https://example.com/foto-previa.webp',
    );
    expect(users.completeCalled, isTrue);
  });
}
