import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/server_clock.dart';

void main() {
  final server = DateTime(2026, 1, 1, 12);
  Duration s(int seconds) => Duration(seconds: seconds);

  /// Teléfono [ahead] segundos adelantado; cada dato es (hora en que se
  /// escribió, demora en llegar).
  Duration error(int ahead, List<(int, int)> seen) {
    late DateTime real;
    final clock = ServerClock(() => real.add(s(ahead)));
    for (final (written, delay) in seen) {
      real = server.add(s(written + delay));
      clock.observe(server.add(s(written)));
    }
    return clock.now().difference(real);
  }

  test('dos teléfonos con relojes distintos dan la misma hora', () {
    const seen = [(0, 0), (10, 1), (20, 0), (30, 2)];
    expect(error(45, seen), Duration.zero);
    expect(error(-45, seen), Duration.zero);
    expect(error(0, seen), Duration.zero);
  });

  test('abrir tarde con un dato viejo no cuenta como reloj adelantado', () {
    expect(error(0, [(0, 100)]), Duration.zero);
    expect(error(0, [(0, 100), (0, 110)]), Duration.zero);
  });

  test('sin datos usa la hora del teléfono', () {
    final clock = ServerClock(() => server)..observe(null);
    expect(clock.now(), server);
  });
}
