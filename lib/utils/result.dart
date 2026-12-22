import 'app_exception.dart';

/// Resultado de una operación que puede fallar: [Ok] con el valor o [Error]
/// con la excepción.
///
/// Los repositorios devuelven [Result] en vez de lanzar: así la UI siempre
/// maneja el error y ningún `throw` se escapa en un `onPressed` (guía oficial
/// de arquitectura de Flutter).
sealed class Result<T> {
  const Result();

  const factory Result.ok(T value) = Ok._;

  const factory Result.error(Exception error) = Error._;
}

/// Operación exitosa con su [value].
final class Ok<T> extends Result<T> {
  const Ok._(this.value);

  final T value;

  @override
  String toString() => 'Result<$T>.ok($value)';
}

/// Operación fallida con su [error].
final class Error<T> extends Result<T> {
  const Error._(this.error);

  final Exception error;

  @override
  String toString() => 'Result<$T>.error($error)';
}

/// Corre [run] y devuelve su valor en un [Ok]. Un [AppException] (mensaje
/// para mostrar) vuelve tal cual; cualquier otro error, con un mensaje
/// genérico.
Future<Result<T>> guardResult<T>(Future<T> Function() run) async {
  try {
    return Result.ok(await run());
  } on AppException catch (e) {
    return Result.error(e);
  } catch (_) {
    return const Result.error(
      AppException('Algo salió mal. Intenta de nuevo.'),
    );
  }
}
