import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/managed_user.dart';
import 'package:taxi_app/utils/command.dart';

/// Conductores y clientes registrados, con buscador.
class AdminUsersViewModel extends ChangeNotifier {
  AdminUsersViewModel({
    required ManagedUserRepository users,
    required AuthRepository auth,
    DateTime Function()? now,
  }) : _repository = users,
       _now = now ?? DateTime.now {
    setDisabled = Command1(
      (change) => users.setDisabled(
        change.user.id,
        change.disabled,
        adminId: auth.currentUserId ?? '',
      ),
    );
    _listen();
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
    _subscription = _repository.watchAll().listen(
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

  Iterable<ManagedUser> _found({required bool drivers}) => (_users ?? const [])
      .where((user) => user.isDriver == drivers && user.matches(_query));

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
    _subscription?.cancel();
    super.dispose();
  }
}
