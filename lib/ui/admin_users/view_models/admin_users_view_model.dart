import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Conductores y clientes registrados, con buscador.
class AdminUsersViewModel extends ChangeNotifier {
  AdminUsersViewModel({
    required ManagedUserRepository users,
    required AuthRepository auth,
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
  }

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

  void search(String query) {
    _query = query;
    notifyListeners();
  }

  Iterable<ManagedUser> _found({required bool drivers}) =>
      ((drivers ? _users : _clients) ?? const <ManagedUser>[]).where(
        (user) => user.isDriver == drivers && user.matches(_query),
      );

  /// Los pendientes, por el pedido más reciente; los demás, como llegan.
  List<ManagedUser> driversWith(DriverStatus status) {
    final found = [
      for (final user in _found(drivers: true))
        if (user.statusAt(now) == status) user,
    ];
    if (status == DriverStatus.pending) {
      found.sort(
        (a, b) => newestFirst(a.activationRequestedAt, b.activationRequestedAt),
      );
    }
    return found;
  }

  /// Del más nuevo al más viejo.
  List<ManagedUser> get clients => [
    for (final user in _found(drivers: false))
      if (user.isRegistrationComplete) user,
  ]..sort((a, b) => newestFirst(a.registeredAt, b.registeredAt));

  /// No terminaron el registro: solo se cuentan.
  int get unfinishedClients =>
      _found(drivers: false).where((u) => !u.isRegistrationComplete).length;

  @override
  void dispose() {
    loadClients.removeListener(notifyListeners);
    _subscription?.cancel();
    super.dispose();
  }
}
