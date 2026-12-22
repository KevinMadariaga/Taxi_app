import 'package:flutter_test/flutter_test.dart';

import '../../../testing/fakes/fake_managed_user_repository.dart';

void main() {
  test('busca por nombre sin acentos, teléfono o placa', () {
    final driver = fakeManagedDriver(firstName: 'Íñigo');
    for (final query in ['inigo', 'ortiz', '3001234', 'abc1', 'ABC-123', '']) {
      expect(driver.matches(query), isTrue, reason: query);
    }
    expect(driver.matches('pedro'), isFalse);
    expect(driver.matches('999'), isFalse);
  });
}
