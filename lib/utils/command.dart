import 'package:flutter/foundation.dart';

import 'result.dart';

typedef CommandAction0<T> = Future<Result<T>> Function();
typedef CommandAction1<T, A> = Future<Result<T>> Function(A);

/// Envuelve una acción del ViewModel y expone si está corriendo, si terminó
/// bien o con error (guía oficial de arquitectura de Flutter).
///
/// No se puede volver a lanzar mientras está corriendo: evita el doble tap en
/// botones como "Continuar con Google" o "Aceptar viaje".
abstract class Command<T> extends ChangeNotifier {
  bool _running = false;

  /// La acción está en curso.
  bool get running => _running;

  Result<T>? _result;

  /// Resultado de la última ejecución; `null` mientras corre o tras
  /// [clearResult].
  Result<T>? get result => _result;

  /// La última ejecución terminó con error.
  bool get error => _result is Error;

  /// La última ejecución terminó bien.
  bool get completed => _result is Ok;

  /// Limpia el último resultado una vez que la UI lo consumió (por ejemplo,
  /// después de navegar o de mostrar el error).
  void clearResult() {
    _result = null;
    notifyListeners();
  }

  Future<void> _execute(CommandAction0<T> action) async {
    if (_running) return;

    _running = true;
    _result = null;
    notifyListeners();

    try {
      _result = await action();
    } finally {
      _running = false;
      notifyListeners();
    }
  }
}

/// [Command] sin argumentos.
final class Command0<T> extends Command<T> {
  Command0(this._action);

  final CommandAction0<T> _action;

  Future<void> execute() => _execute(_action);
}

/// [Command] con un argumento.
final class Command1<T, A> extends Command<T> {
  Command1(this._action);

  final CommandAction1<T, A> _action;

  Future<void> execute(A argument) => _execute(() => _action(argument));
}
