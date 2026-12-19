import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';

void main() {
  test('el token solo se vuelve a guardar si cambió o pasó una semana', () {
    final now = DateTime(2026, 12, 17);
    String saved(String uid, String token, DateTime at) =>
        '$uid|$token|${at.millisecondsSinceEpoch}';
    final day = now.subtract(const Duration(days: 1));
    expect(
      PushService.isTokenSaved(saved('u1', 't1', day), 'u1', 't1', now: now),
      isTrue,
    );
    expect(
      PushService.isTokenSaved(saved('u1', 't1', day), 'u1', 't2', now: now),
      isFalse,
    );
    expect(
      PushService.isTokenSaved(saved('u1', 't1', day), 'u2', 't1', now: now),
      isFalse,
    );
    final old = now.subtract(const Duration(days: 8));
    expect(
      PushService.isTokenSaved(saved('u1', 't1', old), 'u1', 't1', now: now),
      isFalse,
    );
    expect(PushService.isTokenSaved(null, 'u1', 't1', now: now), isFalse);
    expect(PushService.isTokenSaved('basura', 'u1', 't1', now: now), isFalse);
  });

  test('pedidos a la vez del mismo token escriben una sola vez', () async {
    final running = <String, Future<void>>{};
    var writes = 0;
    Future<void> write() async {
      writes++;
      await Future<void>.delayed(Duration.zero);
    }

    await Future.wait([
      PushService.joinInFlight(running, 'u1|t1', write),
      PushService.joinInFlight(running, 'u1|t1', write),
      PushService.joinInFlight(running, 'u1|t1', write),
    ]);
    expect(writes, 1);

    // Terminado, uno nuevo sí vuelve a correr (la semana la decide la caché).
    await PushService.joinInFlight(running, 'u1|t1', write);
    expect(writes, 2);
  });

  test('la llegada en vivo se reconoce, y en iPhone no se dibuja', () async {
    expect(await handleLiveArrival({'type': 'otro'}), isFalse);
    expect(
      await handleLiveArrival({
        'type': 'llegada_en_vivo',
        'title': 'Llega en 3 min',
      }, isAndroid: false),
      isTrue,
    );
  });
}
