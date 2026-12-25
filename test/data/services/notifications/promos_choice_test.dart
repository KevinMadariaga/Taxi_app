import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';

void main() {
  ({bool enabled, bool save}) choice(
    bool? server,
    bool? local, {
    bool changed = false,
  }) =>
      PushService.promosChoice(server: server, local: local, changed: changed);

  test('al entrar manda la cuenta: reinstalar no vuelve a encenderlas', () {
    expect(choice(false, null), (enabled: false, save: false));
    expect(choice(true, false), (enabled: true, save: false));
    expect(choice(null, null), (enabled: true, save: false));
  });

  test('apagadas en una versión vieja: se pasan a la cuenta', () {
    expect(choice(null, false), (enabled: false, save: true));
  });

  test('al cambiarlas manda lo que acaba de elegir', () {
    expect(choice(true, false, changed: true), (enabled: false, save: true));
    expect(choice(false, true, changed: true), (enabled: true, save: true));
  });
}
