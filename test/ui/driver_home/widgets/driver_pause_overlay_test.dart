import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/auth/auth_repository.dart';
import 'package:taxi_app/data/repositories/driver_pause/driver_pause_repository.dart';
import 'package:taxi_app/data/services/driver_pause/driver_pause_firestore_service.dart';
import 'package:taxi_app/domain/models/driver_pause.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_pause_view_model.dart';
import 'package:taxi_app/ui/driver_home/widgets/driver_pause_overlay.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_pause_repository.dart';

void main() {
  final t0 = DateTime(2026, 10, 11, 12);

  group('DriverPause', () {
    test('lo que falta; cero si venció o no hay', () {
      final pause = DriverPause(until: t0.add(const Duration(minutes: 15)));
      expect(pause.remaining(t0), const Duration(minutes: 15));
      expect(
        pause.remaining(t0.add(const Duration(minutes: 16))),
        Duration.zero,
      );
      expect(DriverPause.none.remaining(t0), Duration.zero);
    });

    test('avisa solo cerca del límite, contando las últimas 24 h', () {
      String? warning(int count, Duration ago) => DriverPause(
        cancellations: List.filled(count, t0.subtract(ago)),
      ).cancelWarning(t0);
      expect(warning(3, const Duration(hours: 1)), isNull);
      expect(warning(4, const Duration(hours: 1)), contains('Llevas 4'));
      expect(warning(5, const Duration(hours: 1)), contains('pausa de 15 min'));
      expect(warning(5, const Duration(hours: 25)), isNull);
    });

    test('lee lo que escribe la Cloud Function', () {
      final pause = DriverPauseFirestoreService.parse({
        'bloqueadoHasta': Timestamp.fromDate(t0),
        'cancelaciones': [t0.millisecondsSinceEpoch, 'x'],
      });
      expect(pause.until, t0);
      expect(pause.cancellations, [t0]);
      expect(DriverPauseFirestoreService.parse(null).until, isNull);
    });
  });

  test('cuenta hacia atrás, se quita sola y al volver usa el reloj', () {
    fakeAsync((async) {
      var now = t0;
      final pauses = FakeDriverPauseRepository();
      final vm = DriverPauseViewModel(
        pauses: pauses,
        auth: FakeAuthRepository(currentUserId: 'c1'),
        now: () => now,
      );
      pauses.emit(DriverPause(until: t0.add(const Duration(seconds: 3))));
      async.flushMicrotasks();
      expect(vm.remainingText, '00:03');
      now = t0.add(const Duration(seconds: 3));
      async.elapse(const Duration(seconds: 1));
      expect(vm.isPaused, isFalse);

      pauses.emit(DriverPause(until: now.add(const Duration(minutes: 15))));
      async.flushMicrotasks();
      expect(vm.remainingText, '15:00');
      expect(vm.isByAdmin, isFalse);

      pauses.emit(
        DriverPause(until: now.add(const Duration(hours: 52)), byAdmin: true),
      );
      async.flushMicrotasks();
      expect(vm.remainingText, '2 d 4 h');
      expect(vm.isByAdmin, isTrue);

      pauses.emit(DriverPause(until: now.add(const Duration(minutes: 15))));
      async.flushMicrotasks();
      now = now.add(const Duration(minutes: 20));
      vm.refresh();
      expect(vm.isPaused, isFalse);
      vm.dispose();
    });
  });

  testWidgets('tapa el inicio solo en pausa; cabe en 320 con letra grande', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final pauses = FakeDriverPauseRepository();
    var taps = 0;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<DriverPauseRepository>.value(value: pauses),
          Provider<AuthRepository>.value(
            value: FakeAuthRepository(currentUserId: 'c1'),
          ),
        ],
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                TextButton(
                  onPressed: () => taps++,
                  child: const Text('debajo'),
                ),
                const Positioned.fill(child: DriverPauseOverlay()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('debajo'));
    expect(taps, 1);

    pauses.emit(
      DriverPause(until: DateTime.now().add(const Duration(minutes: 15))),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Pausa por cancelaciones'), findsOneWidget);
    await tester.tap(find.text('debajo'), warnIfMissed: false);
    expect(taps, 1);
    expect(tester.takeException(), isNull);

    // Quita la pausa para cortar su reloj.
    await tester.pumpWidget(const SizedBox());
  });
}
