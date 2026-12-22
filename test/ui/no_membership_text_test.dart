import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Spec 001 RF-3: ninguna pantalla, aviso ni texto de ayuda habla de
/// membresía. Lo único que queda son los pagos de membresía ya registrados,
/// que el administrador sigue consultando en la ficha (RF-45).
void main() {
  test('lib/ui solo menciona la membresía en sus pagos anteriores', () {
    final found = <String>[];
    for (final file in Directory('lib/ui').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      // Spec 001 RF-72: "Terminar membresías" es un texto del administrador,
      // en su Configuración. El conductor sigue sin verla mencionada.
      if (file.path.startsWith('lib/ui/admin_settings/')) continue;
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (line.toLowerCase().contains('membres') &&
            !line.contains('Pagos de membresía')) {
          found.add('${file.path}:${i + 1}: ${line.trim()}');
        }
      }
    }
    expect(found, isEmpty);
  });

  test(
    'en los textos no se dice créditos, monedas, premium ni desbloquear',
    () {
      final words = RegExp(
        r"'[^']*\b(créditos|monedas|premium|desbloquear)\b[^']*'",
        caseSensitive: false,
      );
      final found = <String>[];
      for (final dir in [
        'lib/ui/admin_driver',
        'lib/ui/admin_settings',
        'lib/ui/admin_home',
      ]) {
        for (final file in Directory(dir).listSync(recursive: true)) {
          if (file is! File || !file.path.endsWith('.dart')) continue;
          for (final line in file.readAsLinesSync()) {
            if (words.hasMatch(line)) found.add('${file.path}: ${line.trim()}');
          }
        }
      }
      expect(found, isEmpty);
    },
  );
}
