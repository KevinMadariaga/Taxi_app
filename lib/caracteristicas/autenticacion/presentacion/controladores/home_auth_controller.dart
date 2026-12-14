import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/domain/models/auth_cancelled_exception.dart';
import 'package:taxi_app/domain/models/auth_flow_result.dart';
import 'package:taxi_app/domain/use_cases/sign_in_use_case.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

// ponytail: controller legacy adaptado a SignInUseCase; en la fase 2 de
// docs/plans/auth-session-migration.md lo reemplaza
// ui/auth/login/view_models/login_view_model.dart (con Command).
class HomeAuthController extends ChangeNotifier {
  HomeAuthController({required SignInUseCase signIn}) : _signIn = signIn;

  final SignInUseCase _signIn;

  bool _loading = false;
  String? _errorMessage;

  bool get loading => _loading;
  String? get errorMessage => _errorMessage;

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  Future<AuthFlowResult?> loginWithGoogle() => _login(SignInProvider.google);

  Future<AuthFlowResult?> loginWithApple() => _login(SignInProvider.apple);

  /// Devuelve el resultado, o `null` si se canceló o falló (el error queda
  /// en [errorMessage]). La sesión la guarda el caso de uso.
  Future<AuthFlowResult?> _login(SignInProvider provider) async {
    _loading = true;
    _errorMessage = null;
    notifyListeners();

    final result = await _signIn(provider);

    _loading = false;
    switch (result) {
      case Ok(:final value):
        notifyListeners();
        return value;
      case Error(error: AuthCancelledException()):
        // El usuario abortó el login: no es un error, no se muestra nada.
        break;
      case Error(:final error):
        _errorMessage = _toUiError(error);
    }
    notifyListeners();
    return null;
  }

  /// Los services ya traducen sus errores a [AppException] en español; lo
  /// demás cae a un mensaje genérico: nunca texto crudo de una excepción.
  static String _toUiError(Exception error) => error is AppException
      ? error.message
      : 'No se pudo iniciar sesión. Intenta de nuevo en unos minutos.';
}
