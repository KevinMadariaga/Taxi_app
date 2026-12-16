import 'dart:async';
import 'dart:io';

import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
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

  /// Para las pruebas: en la app es `PushService.syncPromos`.
  final Future<void> Function()? _syncPromos;

  /// Sin red, Firestore deja la escritura en cola y no responde.
  static const _writeTimeout = Duration(seconds: 15);

  /// Sin red, Storage reintenta la subida durante 10 minutos.
  static const _uploadTimeout = Duration(seconds: 60);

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
  Future<Result<AccountProfile>> getAccount(String uid) =>
      _guard(() => _users.getAccount(uid));

  @override
  Future<Result<void>> updateProfile(String uid, ProfileChanges changes) =>
      _guard(() async {
        final photo = await _upload(uid, changes.photo, 'profile');
        final old = photo == null ? null : await _users.getPhotoUrl(uid);
        await _users
            .updateProfile(uid, changes, photoUrl: photo)
            .timeout(_writeTimeout);
        // Solo ahora: borrarla antes dejaba al usuario sin foto si fallaba
        // la subida o el guardado.
        if (photo != null) unawaited(_deletePhoto(uid, old));
      });

  Future<String?> _upload(String uid, File? file, String kind) async =>
      file == null
      ? null
      : await _images
            .uploadReady(uid: uid, file: file, kind: kind)
            .timeout(_uploadTimeout);

  @override
  Future<Result<String>> saveVehicle(
    String uid,
    VehicleChanges vehicle, {
    required bool inUse,
  }) => _guard(() async {
    final uploaded = await _upload(uid, vehicle.photo, 'vehicle');
    final photoUrl = uploaded ?? vehicle.photoUrl;
    await _users
        .saveVehicle(uid, vehicle, photoUrl: photoUrl, inUse: inUse)
        .timeout(_writeTimeout);
    if (uploaded != null) unawaited(_deletePhoto(uid, vehicle.photoUrl));
    return photoUrl;
  });

  @override
  Future<Result<void>> registerDriver(String uid, VehicleChanges vehicle) =>
      _guard(() async {
        // La foto anterior no se borra: puede ser la de su otro vehículo.
        final photoUrl =
            await _upload(uid, vehicle.photo, 'vehicle') ?? vehicle.photoUrl;
        await _users
            .registerDriver(uid, vehicle, photoUrl: photoUrl)
            .timeout(_writeTimeout);
        unawaited((_syncPromos ?? PushService.instance.syncPromos)());
      });

  @override
  Future<Result<List<ContactoEmergencia>>> getEmergencyContacts(String uid) =>
      _guard(() => _users.getEmergencyContacts(uid));

  @override
  Future<Result<void>> saveEmergencyContacts(
    String uid,
    List<ContactoEmergencia> contacts,
  ) => _guard(
    () => _users.saveEmergencyContacts(uid, contacts).timeout(_writeTimeout),
  );

  @override
  Future<Result<void>> deleteProfile(String uid) =>
      _guard(() => _users.delete(uid));

  /// Nunca falla: a lo sumo queda un archivo sin usar.
  Future<void> _deletePhoto(String uid, String? url) async {
    if ((url ?? '').isEmpty) return;
    try {
      // El carro y la moto pueden compartir la foto.
      final account = await _users.getAccount(uid);
      if (account.vehicles.any((v) => v.photoUrl == url)) return;
      await _images.deleteByUrl(url!);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'user_repository: foto anterior');
    }
  }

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
  Future<Result<void>> saveDriverRating(
    String uid, {
    required double average,
    required int count,
  }) => _guard(
    () => _users.saveDriverRating(uid, average: average, count: count),
  );

  @override
  Future<Result<void>> requestActivation(String uid) =>
      _guard(() => _users.requestActivation(uid));

  @override
  Future<Result<void>> sendReceipt(String uid, File receipt) =>
      _guard(() async {
        final url = await _images
            .uploadReceipt(uid: uid, file: receipt)
            .timeout(_uploadTimeout);
        await _users.saveReceipt(uid, url).timeout(_writeTimeout);
      });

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
  Future<Result<void>> switchToDriver(String uid) => _guard(() async {
    await _users.switchToDriver(uid).timeout(_writeTimeout);
    unawaited((_syncPromos ?? PushService.instance.syncPromos)());
  });

  @override
  Future<Result<void>> switchToClient(String uid) => _guard(() async {
    await _users.switchToClient(uid).timeout(_writeTimeout);
    unawaited((_syncPromos ?? PushService.instance.syncPromos)());
  });
}
