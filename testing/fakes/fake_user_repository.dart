import 'dart:async';
import 'dart:io';

import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/user_snapshot.dart';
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

  /// Ubicaciones guardadas con [updateLocation], en orden.
  final List<Coordinates> savedLocations = [];

  @override
  Future<Result<void>> updateLocation(String uid, Coordinates position) async {
    savedLocations.add(position);
    return const Result.ok(null);
  }

  final _driver = StreamController<DriverProfile>.broadcast();

  void emitDriver(DriverProfile profile) => _driver.add(profile);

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

  @override
  Future<Result<void>> expireMembership(String uid) => _driverWrite('vencer');

  @override
  Future<Result<void>> switchToClient(String uid) => _driverWrite('cliente');
}
