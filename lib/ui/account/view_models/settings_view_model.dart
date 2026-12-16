import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

class SettingsViewModel {
  SettingsViewModel({required SessionRepository session}) {
    logout = Command0(() async {
      await session.logout();
      return const Result.ok(null);
    });
  }

  /// Navegar al inicio de sesión ANTES de ejecutarlo.
  late final Command0<void> logout;
}
