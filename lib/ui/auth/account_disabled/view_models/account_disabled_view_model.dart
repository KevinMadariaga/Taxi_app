import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/utils/command.dart';

/// Cierra la sesión apenas se muestra la pantalla de cuenta deshabilitada.
class AccountDisabledViewModel {
  AccountDisabledViewModel({required AuthRepository auth}) {
    signOut = Command0<void>(auth.signOut)..execute();
  }

  late final Command0<void> signOut;
}
