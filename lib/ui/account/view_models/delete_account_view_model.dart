import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_status/driver_status_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

class DeleteAccountViewModel extends ChangeNotifier {
  DeleteAccountViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
    required DriverStatusRepository status,
  }) : _auth = auth,
       _users = users,
       _session = session {
    deleteProfile = Command0(_deleteProfile);
    final uid = auth.currentUserId;
    // Un cliente no tiene saldo: sin documento emite $0.
    if (uid != null) {
      _statusSub = status.watch(uid).listen((value) {
        _balance = value.balance;
        _notify();
      }, onError: (Object _) {});
    }
  }

  static const confirmWord = 'ELIMINAR';

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;
  StreamSubscription<DriverStatus>? _statusSub;
  bool _disposed = false;

  int _balance = 0;

  /// Saldo para comisiones de carreras que pierde al eliminar la cuenta
  /// (RF-38): no se retira ni se devuelve.
  int get balance => _balance;

  /// Primero confirma la identidad: borrando antes el perfil, con una sesión
  /// vieja Firebase no dejaba eliminar la cuenta y quedaba viva y vacía.
  late final Command0<void> deleteProfile;

  bool _accepted = false;
  bool get accepted => _accepted;
  set accepted(bool value) {
    _accepted = value;
    _notify();
  }

  String _word = '';
  set word(String value) {
    _word = value;
    _notify();
  }

  bool get canDelete => _accepted && _word.trim().toUpperCase() == confirmWord;

  Future<Result<void>> _deleteProfile() async {
    final uid = _auth.currentUserId;
    if (uid == null) {
      return const Result.error(AppException('No hay una sesión activa.'));
    }
    final identity = await _auth.confirmIdentity();
    return identity is Error ? identity : _users.deleteProfile(uid);
  }

  /// Elimina la cuenta y cierra la sesión. Llamarlo DESPUÉS de navegar al
  /// inicio de sesión: con las pantallas abiertas, sus escuchas de Firestore
  /// fallan por falta de permiso.
  Future<Result<void>> finish() async {
    final result = await _auth.deleteAccount();
    await _session.logout();
    return result;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _statusSub?.cancel();
    super.dispose();
  }
}
