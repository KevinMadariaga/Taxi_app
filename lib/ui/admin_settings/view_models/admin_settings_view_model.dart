import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/identity/identity_repository.dart';
import 'package:taxi_app/data/repositories/managed_user/managed_user_repository.dart';
import 'package:taxi_app/domain/models/admin_profile.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Cuenta del administrador, la entrada en vigor de la comisión, el fin de la
/// membresía (spec 001 RF-41, RF-64, RF-72) y las dos exigencias de la 004:
/// la tarjeta de propiedad (RF-38) y la identidad de los clientes (RF-2).
class AdminSettingsViewModel extends ChangeNotifier {
  AdminSettingsViewModel({
    required AuthRepository auth,
    required ManagedUserRepository users,
    required DriverStatusRepository status,
    required IdentityRepository identity,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    activate = Command0(status.activateProgram)..addListener(notifyListeners);
    terminate = Command0(status.terminateMemberships)
      ..addListener(notifyListeners);
    setCardRequirement = Command1(status.setCardRequirement)
      ..addListener(notifyListeners);
    setClientRequirement = Command1(identity.setClientRequirement)
      ..addListener(notifyListeners);
    unawaited(_loadProfile(users, auth.currentUserId ?? ''));
    _listen(status.watchProgram(), (value) => _program = value, 'comisión');
    _listen(
      status.watchMissingCards(),
      (value) => _missing = value,
      'tarjetas',
    );
    _listen(
      identity.watchClientRequirement(),
      (value) => _clientRequirement = value,
      'clientes',
    );
  }

  final DateTime Function() _now;
  final _subscriptions = <StreamSubscription<void>>[];
  bool _disposed = false;

  void _listen<T>(Stream<T> stream, void Function(T) onValue, String what) =>
      _subscriptions.add(
        stream.listen(
          (value) {
            onValue(value);
            if (!_disposed) notifyListeners();
          },
          onError: (Object e, StackTrace st) =>
              ErrorReporter.report(e, st, reason: 'ajustes del admin: $what'),
        ),
      );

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

  int? _missing;

  /// "N conductores sin tarjeta aprobada" (RF-41); `null` hasta que llega.
  int? get missingCards => _missing;

  bool? _clientRequirement;

  /// La llave de clientes; `null` hasta que llega.
  bool? get clientRequirement => _clientRequirement;

  /// Ya rige la comisión para todos: sin tarjeta tampoco reciben (RF-38).
  bool get commissionStarted {
    final at = _program?.startsAt;
    return at != null && !at.isAfter(_now());
  }

  /// Encender o apagar "Exigir tarjeta de propiedad" por el servidor.
  late final Command1<void, bool> setCardRequirement;

  /// Encender o apagar "Exigir validación a clientes" por el servidor.
  late final Command1<void, bool> setClientRequirement;

  Future<void> _loadProfile(ManagedUserRepository users, String uid) async {
    final result = await users.adminProfile(uid);
    if (_disposed) return;
    if (result case Ok(:final value)) _profile = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final c in [
      activate,
      terminate,
      setCardRequirement,
      setClientRequirement,
    ]) {
      c.removeListener(notifyListeners);
    }
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    super.dispose();
  }
}
