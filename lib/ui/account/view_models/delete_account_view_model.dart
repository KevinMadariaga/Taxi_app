import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

class DeleteAccountViewModel extends ChangeNotifier {
  DeleteAccountViewModel({
    required AuthRepository auth,
    required UserRepository users,
    required SessionRepository session,
  }) : _auth = auth,
       _users = users,
       _session = session {
    deleteProfile = Command0(_deleteProfile);
  }

  static const confirmWord = 'ELIMINAR';

  final AuthRepository _auth;
  final UserRepository _users;
  final SessionRepository _session;

  /// Primero confirma la identidad: borrando antes el perfil, con una sesión
  /// vieja Firebase no dejaba eliminar la cuenta y quedaba viva y vacía.
  late final Command0<void> deleteProfile;

  bool _accepted = false;
  bool get accepted => _accepted;
  set accepted(bool value) {
    _accepted = value;
    notifyListeners();
  }

  String _word = '';
  set word(String value) {
    _word = value;
    notifyListeners();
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
}
