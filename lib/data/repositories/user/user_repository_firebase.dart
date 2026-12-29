import 'dart:async';
import 'dart:io';

import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/user/profile_image_storage_service.dart';
import 'package:taxi_app/data/services/user/user_firestore_service.dart';
import 'package:taxi_app/data/services/vehicle_card/vehicle_card_service.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/payment_accounts.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'user_repository.dart';

class UserRepositoryFirebase implements UserRepository {
  UserRepositoryFirebase({
    required UserFirestoreService users,
    required ProfileImageStorageService images,
    VehicleCardService? cards,
    Future<void> Function()? syncPromos,
  }) : _users = users,
       _images = images,
       _cards = cards ?? VehicleCardService(),
       _syncPromos = syncPromos;

  final UserFirestoreService _users;
  final ProfileImageStorageService _images;
  final VehicleCardService _cards;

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

  @override
  Future<Result<void>> savePaymentAccounts(
    String uid,
    PaymentAccounts accounts,
  ) => _guard(
    () => _users.savePaymentAccounts(uid, accounts).timeout(_writeTimeout),
  );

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
    CardPhotos? card,
  }) => _guard(() async {
    await _users.keepRootVehicle(uid, vehicle.type).timeout(_writeTimeout);
    final uploaded = await _upload(uid, vehicle.photo, 'vehicle');
    final photoUrl = uploaded ?? vehicle.photoUrl;
    if (card == null) {
      await _users
          .saveVehicle(uid, vehicle, photoUrl: photoUrl, inUse: inUse)
          .timeout(_writeTimeout);
    } else {
      await _cards.submit(
        uid: uid,
        type: vehicle.type,
        photos: card,
        vehicle: vehicle,
        photoUrl: photoUrl,
        inUse: inUse,
      );
    }
    if (uploaded != null) unawaited(_deletePhoto(uid, vehicle.photoUrl));
    return photoUrl;
  });

  @override
  Future<Result<void>> registerDriver(
    String uid,
    VehicleChanges vehicle, {
    CardPhotos? card,
    String? cardSubmissionId,
  }) => _guard(() async {
    if (card == null && cardSubmissionId == null) {
      throw const AppException(
        'Toma las dos fotos de la tarjeta de propiedad.',
      );
    }
    await _users.keepRootVehicle(uid, vehicle.type).timeout(_writeTimeout);
    // La foto anterior no se borra: puede ser la de su otro vehículo.
    final photoUrl =
        await _upload(uid, vehicle.photo, 'vehicle') ?? vehicle.photoUrl;
    await _cards.submit(
      uid: uid,
      type: vehicle.type,
      photos: card,
      reuseId: cardSubmissionId,
      vehicle: vehicle,
      photoUrl: photoUrl,
      registration: true,
    );
    unawaited((_syncPromos ?? PushService.instance.syncPromos)());
  });

  @override
  Future<Result<void>> submitCard(String uid, String type, CardPhotos card) =>
      _guard(() => _cards.submit(uid: uid, type: type, photos: card));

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
  Future<Result<void>> markDriverRegistrationStarted(String uid) => _guard(
    () => _users.markDriverRegistrationStarted(uid).timeout(_writeTimeout),
  );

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
