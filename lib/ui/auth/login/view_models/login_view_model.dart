import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

/// Estado del login con Google o Apple. La vista navega según el destino
/// del resultado; la sesión la guarda el caso de uso.
class LoginViewModel extends ChangeNotifier {
  LoginViewModel({required SignInUseCase signInUseCase})
    : _signInUseCase = signInUseCase {
    signIn = Command1<AuthFlowResult, SignInProvider>(_signIn)
      ..addListener(notifyListeners);
  }

  final SignInUseCase _signInUseCase;

  late final Command1<AuthFlowResult, SignInProvider> signIn;

  /// Proveedor que está autenticando ahora mismo, para mostrar la carga
  /// dentro de su propio botón.
  SignInProvider? _activeProvider;
  SignInProvider? get activeProvider => signIn.running ? _activeProvider : null;

  /// Mensaje para el banner, o `null`. Cancelar no es un error: no se muestra.
  String? get errorMessage => switch (signIn.result) {
    Error(error: AuthCancelledException()) => null,
    Error(error: AppException(:final message)) => message,
    Error() => 'No se pudo iniciar sesión. Intenta de nuevo en unos minutos.',
    _ => null,
  };

  Future<Result<AuthFlowResult>> _signIn(SignInProvider provider) {
    _activeProvider = provider;
    return _signInUseCase(provider);
  }

  @override
  void dispose() {
    // Sin `signIn.dispose()`: si la vista se cierra con el login en curso,
    // el `notifyListeners` final del Command reventaría.
    signIn.removeListener(notifyListeners);
    super.dispose();
  }
}
