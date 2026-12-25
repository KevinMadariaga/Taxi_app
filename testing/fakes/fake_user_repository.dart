import 'dart:async';
import 'dart:io';

import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/profile_changes.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/utils/result.dart';

/// Perfil de prueba con valores por defecto válidos (cliente completo).
AppUser fakeAppUser({
  String id = 'u1',
  String firstName = 'Ana',
  String lastName = 'Pérez',
  String phone = '3001234567',
  String photoUrl = 'https://example.com/foto.webp',
  UserRole role = UserRole.client,
  bool isProfileComplete = true,
  bool isDisabled = false,
  String? email,
}) => AppUser(
  id: id,
  firstName: firstName,
  lastName: lastName,
  phone: phone,
  photoUrl: photoUrl,
  role: role,
  isProfileComplete: isProfileComplete,
  isDisabled: isDisabled,
  createdAt: DateTime(2026, 1, 1),
  email: email,
);

/// [UserRepository] en memoria: guarda un solo perfil ([user]).
class FakeUserRepository implements UserRepository {
  FakeUserRepository({this.user, this.ensureResult, this.startupResult});

  AppUser? user;

  /// Respuesta fija de [ensureClientProfile]; por defecto devuelve [user].
  Result<AppUser>? ensureResult;

  /// Respuesta fija de [getUserForStartup]; por defecto [user] confirmado.
  Result<UserSnapshot>? startupResult;

  bool completeCalled = false;

  /// Perfil de la pantalla Cuenta; `null` = falla la lectura.
  AccountProfile? account = const AccountProfile(
    driver: DriverProfile(id: 'u1'),
    firstName: 'Ana',
    lastName: 'Pérez',
    phone: '3001234567',
    email: 'ana@example.com',
  );

  @override
  Future<Result<AccountProfile>> getAccount(String uid) async =>
      switch (account) {
        final value? => Result.ok(value),
        null => Result.error(Exception('unavailable')),
      };

  /// Cambios guardados con [updateProfile], en orden.
  final profileChanges = <ProfileChanges>[];
  Result<void> updateProfileResult = const Result.ok(null);

  @override
  Future<Result<void>> updateProfile(String uid, ProfileChanges changes) async {
    profileChanges.add(changes);
    return updateProfileResult;
  }

  /// Contactos de emergencia; `null` = falla la lectura.
  List<ContactoEmergencia>? contacts = [];
  Result<void> saveContactsResult = const Result.ok(null);

  @override
  Future<Result<List<ContactoEmergencia>>> getEmergencyContacts(
    String uid,
  ) async => switch (contacts) {
    final value? => Result.ok(value),
    null => Result.error(Exception('unavailable')),
  };

  @override
  Future<Result<void>> saveEmergencyContacts(
    String uid,
    List<ContactoEmergencia> value,
  ) async {
    if (saveContactsResult is Ok) contacts = value;
    return saveContactsResult;
  }

  bool profileDeleted = false;
  Result<void> deleteResult = const Result.ok(null);

  @override
  Future<Result<void>> deleteProfile(String uid) async {
    profileDeleted = deleteResult is Ok;
    return deleteResult;
  }

  @override
  Future<Result<AppUser?>> getUser(String uid) async => Result.ok(user);

  @override
  Future<Result<UserSnapshot>> getUserForStartup(String uid) async =>
      startupResult ??
      Result.ok(UserSnapshot(user: user, confirmedByServer: true));

  @override
  Future<Result<AppUser>> ensureClientProfile({
    required String uid,
    required String? displayName,
    required String? email,
  }) async =>
      ensureResult ??
      Result.ok(
        user ??= fakeAppUser(
          id: uid,
          firstName: displayName ?? '',
          lastName: '',
          phone: '',
          photoUrl: '',
          isProfileComplete: false,
          email: email,
        ),
      );

  @override
  Future<Result<String>> uploadProfilePhoto({
    required String uid,
    required File photo,
  }) async => const Result.ok('https://example.com/nueva-foto.webp');

  @override
  Future<Result<void>> completeClientProfile({
    required String uid,
    required String firstName,
    required String lastName,
    required String phone,
    required String photoUrl,
    String? email,
  }) async {
    completeCalled = true;
    user = fakeAppUser(
      id: uid,
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      photoUrl: photoUrl,
      email: email,
    );
    return const Result.ok(null);
  }

  /// Promedios guardados con [saveDriverRating], en orden.
  final driverRatings = <({double average, int count})>[];

  @override
  Future<Result<void>> saveDriverRating(
    String uid, {
    required double average,
    required int count,
  }) async {
    driverRatings.add((average: average, count: count));
    return const Result.ok(null);
  }

  final _driver = StreamController<DriverProfile>.broadcast();

  void emitDriver(DriverProfile profile) => _driver.add(profile);
  void failDriver(Object error) => _driver.addError(error);

  /// Escrituras del conductor, en orden.
  final driverCalls = <String>[];
  Result<void> driverWriteResult = const Result.ok(null);

  Future<Result<void>> _driverWrite(String call) async {
    driverCalls.add(call);
    return driverWriteResult;
  }

  @override
  Stream<DriverProfile> watchDriver(String uid) => _driver.stream;

  @override
  Future<Result<void>> setDriverAvailable(String uid, bool available) =>
      _driverWrite(available ? 'conectar' : 'desconectar');

  /// Vehículos guardados con [saveVehicle] y [registerDriver], en orden.
  final savedVehicles = <({VehicleChanges vehicle, bool inUse})>[];

  /// Tarjetas enviadas con [saveVehicle], [registerDriver] y [submitCard],
  /// en orden: las fotos o el `submissionId` reutilizado.
  final sentCards = <({String type, CardPhotos? photos, String? reusedId})>[];

  @override
  Future<Result<String>> saveVehicle(
    String uid,
    VehicleChanges vehicle, {
    required bool inUse,
    CardPhotos? card,
  }) async {
    if (driverWriteResult case Error(:final error)) return Result.error(error);
    savedVehicles.add((vehicle: vehicle, inUse: inUse));
    if (card != null) {
      sentCards.add((type: vehicle.type, photos: card, reusedId: null));
    }
    return Result.ok(vehicle.photoUrl);
  }

  @override
  Future<Result<void>> registerDriver(
    String uid,
    VehicleChanges vehicle, {
    CardPhotos? card,
    String? cardSubmissionId,
  }) async {
    savedVehicles.add((vehicle: vehicle, inUse: true));
    if (card != null || cardSubmissionId != null) {
      sentCards.add((
        type: vehicle.type,
        photos: card,
        reusedId: cardSubmissionId,
      ));
    }
    return _driverWrite('registro');
  }

  @override
  Future<Result<void>> submitCard(
    String uid,
    String type,
    CardPhotos card,
  ) async {
    final result = await _driverWrite('tarjeta');
    if (result is Ok) {
      sentCards.add((type: type, photos: card, reusedId: null));
    }
    return result;
  }

  /// Veces que se abrió "Ser conductor".
  int registrationsStarted = 0;

  @override
  Future<Result<void>> markDriverRegistrationStarted(String uid) async {
    registrationsStarted++;
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> switchToDriver(String uid) => _driverWrite('conductor');

  @override
  Future<Result<void>> switchToClient(String uid) => _driverWrite('cliente');
}
