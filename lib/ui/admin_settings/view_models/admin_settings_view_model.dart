import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Cuenta del administrador, la entrada en vigor de la comisión y el fin de la
/// membresía (spec 001 RF-41, RF-64, RF-72).
class AdminSettingsViewModel extends ChangeNotifier {
  AdminSettingsViewModel({
    required AuthRepository auth,
    required ManagedUserRepository users,
    required DriverStatusRepository status,
  }) {
    activate = Command0(status.activateProgram)..addListener(notifyListeners);
    terminate = Command0(status.terminateMemberships)
      ..addListener(notifyListeners);
    unawaited(_loadProfile(users, auth.currentUserId ?? ''));
    _subscription = status.watchProgram().listen(
      (program) {
        _program = program;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) =>
          ErrorReporter.report(e, st, reason: 'ajustes del admin: comisión'),
    );
  }

  StreamSubscription<CommissionProgram>? _subscription;
  bool _disposed = false;

  AdminProfile _profile = const AdminProfile();
  AdminProfile get profile => _profile;

  CommissionProgram? _program;

  /// `null` hasta que llega `config/comision`.
  CommissionProgram? get program => _program;

  /// Todavía no rige para todos. Una vez activada no se deshace.
  bool get canActivate => _program != null && _program!.startsAt == null;

  /// Registra el instante con la hora del servidor.
  late final Command0<void> activate;

  /// Sin fin de la membresía ni entrada en vigor, que también la termina.
  bool get canTerminate =>
      _program != null &&
      _program!.startsAt == null &&
      _program!.membershipEndedAt == null;

  /// Registra el fin de la membresía con la hora del servidor.
  late final Command0<void> terminate;

  Future<void> _loadProfile(ManagedUserRepository users, String uid) async {
    final result = await users.adminProfile(uid);
    if (_disposed) return;
    if (result case Ok(:final value)) _profile = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    activate.removeListener(notifyListeners);
    terminate.removeListener(notifyListeners);
    _subscription?.cancel();
    super.dispose();
  }
}
