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
}
