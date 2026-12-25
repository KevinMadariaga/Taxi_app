import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

enum UserFilter { all, validated, pending }

/// Conductores y clientes registrados, con buscador y si ya están validados.
class AdminUsersViewModel extends ChangeNotifier {
  AdminUsersViewModel({
    required ManagedUserRepository users,
    required AuthRepository auth,
    required DriverStatusRepository status,
    DateTime Function()? now,
  }) : _repository = users,
       _now = now ?? DateTime.now {
    setDisabled = Command1((change) async {
      final result = await users.setDisabled(
        change.user.id,
        change.disabled,
        adminId: auth.currentUserId ?? '',
      );
      // Los clientes no se escuchan en vivo: se corrige la lista a mano.
      if (result is Ok && !change.user.isDriver) {
        _clients = [
          for (final c in _clients ?? const <ManagedUser>[])
            c.id == change.user.id
                ? c.copyWith(isDisabled: change.disabled)
                : c,
        ];
        notifyListeners();
      }
      return result;
    });
    loadClients = Command0(() async {
      final result = await users.loadClients();
      if (result case Ok(:final value)) _clients = value;
      return result;
    })..addListener(notifyListeners);
    _listen();
    _statusSubscription = status.watchVerified().listen(
      (value) {
        _verified = value;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) =>
          ErrorReporter.report(e, st, reason: 'validados del admin'),
    );
  }

  late final StreamSubscription<void> _statusSubscription;

  /// Cuentas con la identidad validada; `null` hasta que llegan o si no se
  /// pudieron leer.
  Map<String, DriverStatus>? _verified;

  /// Ya se sabe quién está validado: sin eso no hay filtro ni sellos.
  bool get knowsValidation => _verified != null;

  /// Lo primero que le falta; `null` si está validado. Un cliente solo valida
  /// su identidad.
  ValidationStep? missingOf(ManagedUser user) {
    final missing = (_verified?[user.id] ?? DriverStatus.empty).missingStep;
    return user.isDriver || missing == ValidationStep.identity ? missing : null;
  }

  var _driverFilter = UserFilter.all;
  var _clientFilter = UserFilter.all;

  UserFilter filterOf({required bool drivers}) =>
      drivers ? _driverFilter : _clientFilter;

  void setFilter(UserFilter value, {required bool drivers}) {
    drivers ? _driverFilter = value : _clientFilter = value;
    notifyListeners();
  }

  bool _passes(ManagedUser user, UserFilter filter) => switch (filter) {
    UserFilter.all => true,
    UserFilter.validated => missingOf(user) == null,
    UserFilter.pending => missingOf(user) != null,
  };

  /// Cuántos hay en cada filtro, con la búsqueda aplicada.
  int countOf(UserFilter filter, {required bool drivers}) =>
      _listed(drivers: drivers).where((u) => _passes(u, filter)).length;

  /// Los clientes se leen una vez, al abrir su pestaña.
  late final Command0<List<ManagedUser>> loadClients;
  List<ManagedUser>? _clients;

  bool get clientsLoading => _clients == null && !loadClients.error;
  bool get clientsFailed => _clients == null && loadClients.error;

  /// Al ver la pestaña Clientes por primera vez.
  void openClients() {
    if (_clients == null && !loadClients.running) loadClients.execute();
  }

  final ManagedUserRepository _repository;
  final DateTime Function() _now;
  DateTime get now => _now();

  late final Command1<void, ({ManagedUser user, bool disabled})> setDisabled;

  StreamSubscription<List<ManagedUser>>? _subscription;

  List<ManagedUser>? _users;
  bool _failed = false;

  bool get isLoading => _users == null && !_failed;
  bool get failed => _users == null && _failed;

  void _listen() {
    _subscription = _repository.watchDrivers().listen(
      (users) {
        _users = users;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) {
        ErrorReporter.report(e, st, reason: 'usuarios del admin');
        _failed = true;
        notifyListeners();
      },
    );
  }

  void retry() {
    _subscription?.cancel();
    _failed = false;
    _listen();
    notifyListeners();
  }

  String _query = '';
  String get query => _query;

  void search(String query) {
    _query = query;
    notifyListeners();
  }

  Iterable<ManagedUser> _found({required bool drivers}) =>
      ((drivers ? _users : _clients) ?? const <ManagedUser>[]).where(
        (user) => user.isDriver == drivers && user.matches(_query),
      );

  /// Los que salen en la lista: sin los clientes a medio registrar.
  Iterable<ManagedUser> _listed({required bool drivers}) => _found(
    drivers: drivers,
  ).where((user) => drivers || user.isRegistrationComplete);

  /// El que pidió ser conductor más reciente primero; sin fecha, por nombre.
  List<ManagedUser> get drivers =>
      [..._listed(drivers: true).where((u) => _passes(u, _driverFilter))]
        ..sort((a, b) {
          final byDate = newestFirst(
            a.activationRequestedAt,
            b.activationRequestedAt,
          );
          return byDate != 0 ? byDate : a.name.compareTo(b.name);
        });

  /// Del más nuevo al más viejo.
  List<ManagedUser> get clients =>
      [..._listed(drivers: false).where((u) => _passes(u, _clientFilter))]
        ..sort((a, b) => newestFirst(a.registeredAt, b.registeredAt));

  /// No terminaron el registro: solo se cuentan.
  int get unfinishedClients =>
      _found(drivers: false).where((u) => !u.isRegistrationComplete).length;

  @override
  void dispose() {
    loadClients.removeListener(notifyListeners);
    _subscription?.cancel();
    _statusSubscription.cancel();
    super.dispose();
  }
}
