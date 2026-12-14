import 'dart:io';

import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// Datos del formulario "completar registro".
class CompleteProfileParams {
  const CompleteProfileParams({
    required this.uid,
    required this.firstName,
    required this.lastName,
    required this.phone,
    this.photo,
    this.email,
  });

  final String uid;
  final String firstName;
  final String lastName;
  final String phone;

  /// Foto nueva; `null` si se conserva la que ya estaba guardada.
  final File? photo;
  final String? email;
}

/// Completa el registro del cliente: sube la foto si hay una nueva, guarda
/// los datos, sincroniza el nombre en Auth y recuerda la sesión.
class CompleteProfileUseCase {
  CompleteProfileUseCase({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
  }) : _auth = auth,
       _users = users,
       _session = session;

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;

  Future<Result<AppUser>> call(CompleteProfileParams p) async {
    String photoUrl;
    switch (await _users.getUser(p.uid)) {
      case Ok(:final value):
        photoUrl = value?.photoUrl ?? '';
      case Error(:final error):
        return Result.error(error);
    }

    final photo = p.photo;
    if (photo != null) {
      switch (await _users.uploadProfilePhoto(uid: p.uid, photo: photo)) {
        case Ok(:final value):
          photoUrl = value;
        case Error(:final error):
          return Result.error(error);
      }
    }

    // Única escritura real de `isProfileComplete: true`: sin foto no se marca
    // completo, aunque la UI ya lo haya validado. Ni Google ni Apple guardan
    // foto en el alta, así que un cliente nuevo siempre llega aquí sin ella.
    if (photoUrl.trim().isEmpty) {
      return const Result.error(
        AppException('Toma una foto de perfil para continuar.'),
      );
    }

    final saved = await _users.completeClientProfile(
      uid: p.uid,
      firstName: p.firstName,
      lastName: p.lastName,
      phone: p.phone,
      photoUrl: photoUrl,
      email: p.email,
    );
    if (saved case Error(:final error)) return Result.error(error);

    // Igual que al iniciar sesión: ningún lector debe caer en el nombre
    // viejo del proveedor.
    await _auth.syncDisplayName('${p.firstName} ${p.lastName}'.trim());

    switch (await _users.getUser(p.uid)) {
      case Ok(value: final user?):
        // Con el perfil ya completo en caché, reabrir la app sin red no
        // vuelve a pedir el registro.
        await _session.save(user);
        return Result.ok(user);
      case Ok():
        return const Result.error(
          AppException('No fue posible cargar el perfil actualizado.'),
        );
      case Error(:final error):
        return Result.error(error);
    }
  }
}
