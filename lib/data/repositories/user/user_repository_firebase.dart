import 'dart:async';
import 'dart:io';

import 'package:taxi_app/core/services/fcm_service.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/utils/result.dart';

import 'user_repository.dart';

class UserRepositoryFirebase implements UserRepository {
  UserRepositoryFirebase({
    required UserFirestoreService users,
    required ProfileImageStorageService images,
    Future<void> Function()? syncPromos,
  }) : _users = users,
       _images = images,
       _syncPromos = syncPromos;

  final UserFirestoreService _users;
  final ProfileImageStorageService _images;

  // ponytail: las promos por rol siguen en `FcmService` (core) hasta migrar
  // notificaciones.
  final Future<void> Function()? _syncPromos;

  /// Sin red, Firestore deja la escritura en cola y no responde.
  static const _writeTimeout = Duration(seconds: 15);

  /// Convierte cualquier excepción del service en [Result]: ningún `throw`
  /// sale del repositorio.
  Future<Result<T>> _guard<T>(Future<T> Function() action) async {
    try {
      return Result.ok(await action());
    } on Exception catch (e) {
      return Result.error(e);
    }
  }

  @override
  Future<Result<AppUser?>> getUser(String uid) =>
      _guard(() => _users.getById(uid));

  @override
  Future<Result<UserSnapshot>> getUserForStartup(String uid) =>
      _guard(() => _users.getForStartup(uid));

  @override
  Future<Result<AppUser>> ensureClientProfile({
    required String uid,
    required String? displayName,
    required String? email,
  }) => _guard(
    () => _users.ensureClientProfile(
      uid: uid,
      displayName: displayName,
      email: email,
    ),
  );

  @override
  Future<Result<String>> uploadProfilePhoto({
    required String uid,
    required File photo,
  }) => _guard(() => _images.upload(uid: uid, file: photo));

  @override
  Future<Result<void>> updateLocation(String uid, Coordinates position) =>
      _guard(() => _users.updateLocation(uid, position));

  @override
  Future<Result<void>> completeClientProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
    required String photoUrl,
    String? email,
  }) => _guard(
    () => _users.completeClientProfile(
      uid: uid,
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      photoUrl: photoUrl,
      email: email,
    ),
  );

  @override
  Stream<DriverProfile> watchDriver(String uid) => _users.watchDriver(uid);

  @override
  Future<Result<void>> setDriverAvailable(String uid, bool available) => _guard(
    () => _users.setDriverAvailable(uid, available).timeout(_writeTimeout),
  );

  @override
  Future<Result<void>> expireMembership(String uid) =>
      _guard(() => _users.expireMembership(uid));

  @override
  Future<Result<void>> switchToClient(String uid) => _guard(() async {
    await _users.switchToClient(uid).timeout(_writeTimeout);
    unawaited((_syncPromos ?? FcmService.instance.sincronizarPromos)());
  });
}
