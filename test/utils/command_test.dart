import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

void main() {
  test('expone running mientras corre y el resultado al terminar', () async {
    final pendiente = Completer<Result<int>>();
    final command = Command0<int>(() => pendiente.future);

    final ejecucion = command.execute();
    expect(command.running, isTrue);
    expect(command.result, isNull);

    pendiente.complete(const Result.ok(7));
    await ejecucion;

    expect(command.running, isFalse);
    expect(command.completed, isTrue);
    expect((command.result! as Ok<int>).value, 7);
  });

  test('no se ejecuta dos veces a la vez (doble tap)', () async {
    var llamadas = 0;
    final pendiente = Completer<Result<void>>();
    final command = Command1<void, String>((_) {
      llamadas++;
      return pendiente.future;
    });

    final primera = command.execute('google');
    final segunda = command.execute('google');
    pendiente.complete(const Result.ok(null));
    await Future.wait([primera, segunda]);

    expect(llamadas, 1);
  });

  test('marca error y clearResult lo limpia', () async {
    final command = Command0<void>(
      () async => const Result.error(NoConnectionException()),
    );

    await command.execute();
    expect(command.error, isTrue);
    expect(
      (command.result! as Error<void>).error,
      isA<NoConnectionException>(),
    );

    command.clearResult();
    expect(command.result, isNull);
  });
}
