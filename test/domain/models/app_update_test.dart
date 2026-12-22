import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/app_update.dart';

AppUpdate _update({String? title, String? message, String? store}) => AppUpdate(
  installedVersion: '1.0.13',
  storeVersion: store,
  hasUpdate: true,
  isMandatory: true,
  title: title,
  message: message,
);

void main() {
  test('usa el título y el texto de Remote Config, sin espacios', () {
    final u = _update(title: '  Nueva Ride ', message: ' Actualiza ya. ');
    expect(u.title, 'Nueva Ride');
    expect(u.message, 'Actualiza ya.');
  });

  for (final raw in [null, '', '   ']) {
    test('con la clave ${raw == null ? 'ausente' : '"$raw"'} usa el texto '
        'por defecto', () {
      final u = _update(title: raw, message: raw);
      expect(u.title, 'Hay una nueva versión de Ride');
      expect(
        u.message,
        'Actualiza Ride para seguir usándola con las últimas mejoras.',
      );
    });
  }

  test('cada clave cae a su texto por defecto por separado', () {
    final u = _update(title: 'Solo título', message: ' ');
    expect(u.title, 'Solo título');
    expect(u.message, AppUpdate.defaultMessage);
  });

  test('la línea de versiones', () {
    expect(
      _update(store: '1.0.14').versionLine,
      'Versión 1.0.14 · Tu versión 1.0.13',
    );
    expect(_update().versionLine, 'Tu versión 1.0.13');
    expect(_update(store: ' ').versionLine, 'Tu versión 1.0.13');
  });
}
