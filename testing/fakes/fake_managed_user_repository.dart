import 'dart:async';

import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/account_profile.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

ManagedUser fakeManagedDriver({
  String id = 'd1',
  String firstName = 'Jairo',
  String lastName = 'Ortiz',
  bool requested = false,
  bool isDisabled = false,
}) => ManagedUser(
  profile: AccountProfile(
    firstName: firstName,
    lastName: lastName,
    phone: '300 123 4567',
    driver: DriverProfile(
      id: id,
      name: '$firstName $lastName',
      plate: 'ABC-123',
      vehicleType: 'carro',
      vehicleModel: 'Spark',
      vehicleColor: 'Rojo',
      rating: 4.8,
      ratingCount: 12,
    ),
  ),
  isDriver: true,
  isRegistrationComplete: true,
  activationRequested: requested,
  activationRequestedAt: requested ? DateTime(2026, 12, 16, 8) : null,
  isDisabled: isDisabled,
);

ManagedUser fakeManagedClient({
  String id = 'c1',
  String firstName = 'Ana',
  bool isRegistrationComplete = true,
  DateTime? registeredAt,
  bool isDisabled = false,
}) => ManagedUser(
  profile: AccountProfile(
    firstName: firstName,
    lastName: 'Pérez',
    phone: '3110000000',
    driver: DriverProfile(id: id),
  ),
  isRegistrationComplete: isRegistrationComplete,
  registeredAt: registeredAt,
  isDisabled: isDisabled,
);

/// [ManagedUserRepository] en memoria: cada lista nueva se emite a todos.
class FakeManagedUserRepository implements ManagedUserRepository {
  FakeManagedUserRepository([this._users = const []]);

  List<ManagedUser> _users;
  final _changes = StreamController<void>.broadcast();

  void emit(List<ManagedUser> users) {
    _users = users;
    _changes.add(null);
  }

  bool fail = false;
  final calls = <String>[];

  Stream<T> _live<T>(T Function() read) async* {
    if (fail) throw Exception('sin red');
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  @override
  Stream<List<ManagedUser>> watchDrivers() =>
      _live(() => [..._users.where((u) => u.isDriver)]);

  int clientLoads = 0;

  /// Solo falla leer el perfil del administrador.
  bool failProfile = false;

  @override
  Future<Result<List<ManagedUser>>> loadClients() async {
    if (fail) return const Result.error(AppException('Revisa tu conexión.'));
    clientLoads++;
    return Result.ok([..._users.where((u) => !u.isDriver)]);
  }

  @override
  Stream<ManagedUser?> watch(String userId) =>
      _live(() => _users.where((u) => u.id == userId).firstOrNull);

  Future<Result<void>> _write(String call) async {
    if (fail) return const Result.error(AppException('Revisa tu conexión.'));
    calls.add(call);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> removeDriver(String userId) => _write('quitar $userId');

  @override
  Future<Result<void>> setDisabled(
    String userId,
    bool disabled, {
    required String adminId,
  }) => _write('${disabled ? 'deshabilitar' : 'habilitar'} $userId $adminId');

  bool notifyAllRequests = true;

  @override
  Future<Result<void>> setRequestAlerts(
    String adminId, {
    required bool all,
  }) async {
    final result = await _write('avisos $adminId $all');
    if (result is Ok) notifyAllRequests = all;
    return result;
  }

  @override
  Future<Result<AdminProfile>> adminProfile(String adminId) async =>
      fail || failProfile
      ? const Result.error(AppException('Revisa tu conexión.'))
      : Result.ok(
          AdminProfile(
            name: 'Kevin',
            email: 'admin@example.com',
            notifyAllRequests: notifyAllRequests,
          ),
        );
}
