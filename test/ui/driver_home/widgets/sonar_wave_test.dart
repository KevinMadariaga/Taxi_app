import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/ui/driver_home/widgets/sonar_wave.dart';

void main() {
  final navigator = GlobalKey<NavigatorState>();

  Future<void> show(WidgetTester tester, {bool visible = true}) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: Center(child: SonarWave(isVisible: visible)),
      ),
    );
    await tester.pump();
  }

  bool playing(WidgetTester tester) => tester.hasRunningAnimations;

  /// Cumple los 5 minutos y deja correr un cuadro.
  Future<void> wait(WidgetTester tester) async {
    await tester.pump(SonarWave.interval);
    await tester.pump(const Duration(milliseconds: 100));
  }

  void background(WidgetTester tester) {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  void foreground(WidgetTester tester) {
    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
  }

  testWidgets('sale al entrar, se apaga y repite a los 5 minutos', (
    tester,
  ) async {
    await show(tester);
    expect(playing(tester), isTrue);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(playing(tester), isFalse);
    await tester.pump(const Duration(minutes: 4));
    await tester.pump();
    expect(playing(tester), isFalse);
    await tester.pump(const Duration(minutes: 1));
    await tester.pump(const Duration(milliseconds: 100));
    expect(playing(tester), isTrue);
  });

  testWidgets('no sale con el inicio tapado u otra pestaña', (tester) async {
    await show(tester);
    await show(tester, visible: false);
    expect(playing(tester), isFalse);
    await wait(tester);
    expect(playing(tester), isFalse);

    await show(tester);
    navigator.currentState!.push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const SizedBox(),
      ),
    );
    await tester.pump();
    await wait(tester);
    expect(playing(tester), isFalse);
  });

  testWidgets('en segundo plano no sale, y al volver cuenta de cero', (
    tester,
  ) async {
    await show(tester);
    await tester.pump(const Duration(minutes: 4));
    background(tester);
    await tester.pump(const Duration(minutes: 20));
    foreground(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(playing(tester), isFalse);
    await wait(tester);
    expect(playing(tester), isTrue);
  });
}
