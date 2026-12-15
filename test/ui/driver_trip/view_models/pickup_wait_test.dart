import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/driver_trip/view_models/pickup_wait.dart';

void main() {
  final now = DateTime(2026, 1, 1, 12);

  test('al acabarse el tiempo avisa una sola vez', () {
    fakeAsync((async) {
      var timeouts = 0;
      final wait = PickupWait(
        onChange: () {},
        onTimeout: () => timeouts++,
        now: () => now,
      )..start(now.subtract(const Duration(seconds: 175)));
      expect(wait.secondsLeft, 5);
      async.elapse(const Duration(seconds: 4));
      expect(wait.secondsLeft, 1);
      expect(timeouts, 0);
      async.elapse(const Duration(minutes: 1));
      expect(wait.secondsLeft, 0);
      expect(timeouts, 1);
    });
  });

  test('si el cliente confirma, la cuenta se detiene', () {
    fakeAsync((async) {
      var timeouts = 0;
      final wait = PickupWait(
        onChange: () {},
        onTimeout: () => timeouts++,
        now: () => now,
      )..start(null);
      wait.confirm();
      async.elapse(const Duration(minutes: 5));
      expect(timeouts, 0);
      expect(wait.secondsLeft, 180);
    });
  });

  test('más tiempo: vuelve a contar aunque ya hubiera llegado a cero', () {
    fakeAsync((async) {
      var timeouts = 0;
      final wait = PickupWait(
        onChange: () {},
        onTimeout: () => timeouts++,
        now: () => now.add(async.elapsed),
      )..start(now.subtract(const Duration(seconds: 179)));
      async.elapse(const Duration(seconds: 10));
      expect(timeouts, 1);

      wait.sync(now.add(const Duration(seconds: 10)));
      expect(wait.secondsLeft, 180);
      async.elapse(const Duration(seconds: 60));
      expect(wait.secondsLeft, 120);
      expect(timeouts, 1);
      wait.dispose();
    });
  });
}
