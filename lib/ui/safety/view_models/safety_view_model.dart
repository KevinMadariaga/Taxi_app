import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/modelos/contacto_emergencia.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Seguridad: contactos de emergencia del cliente o del conductor.
class SafetyViewModel extends ChangeNotifier {
  SafetyViewModel({required AuthRepository auth, required UserRepository users})
    : _auth = auth,
      _users = users {
    load = Command0(_load)..addListener(_notify);
    save = Command1(_save)..addListener(_notify);
    load.execute();
  }

  static const maxContacts = 5;

  final AuthRepository _auth;
  final UserRepository _users;

  late final Command0<void> load;

  /// Recibe la lista completa. Si falla, vuelve la anterior.
  late final Command1<void, List<ContactoEmergencia>> save;

  List<ContactoEmergencia>? _contacts;

  /// `null` mientras no se conozcan. Sin ellos no se puede agregar: se guarda
  /// la lista completa y se borrarían los que ya tenía.
  List<ContactoEmergencia>? get contacts => _contacts;

  Future<Result<void>> _load() async {
    final uid = _auth.currentUserId;
    if (uid == null) return const Result.error(AppException('Sin sesión.'));
    switch (await _users.getEmergencyContacts(uid)) {
      case Error(:final error):
        return Result.error(error);
      case Ok(:final value):
        _contacts = value;
        return const Result.ok(null);
    }
  }

  Future<Result<void>> _save(List<ContactoEmergencia> next) async {
    final uid = _auth.currentUserId;
    final previous = _contacts;
    if (uid == null || previous == null) {
      return const Result.error(AppException('Sin sesión.'));
    }
    _contacts = next;
    _notify();
    final result = await _users.saveEmergencyContacts(uid, next);
    if (result is Error) _contacts = previous;
    return result;
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    load.removeListener(_notify);
    save.removeListener(_notify);
    super.dispose();
  }
}
