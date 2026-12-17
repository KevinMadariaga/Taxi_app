import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/data/repositories/stats/stats_repository.dart';
import 'package:taxi_app/domain/models/day_stats.dart';
import 'package:taxi_app/ui/admin_stats/widgets/admin_stats_screen.dart';
import 'package:taxi_app/ui/admin_stats/widgets/stats_charts.dart';

import '../../../testing/fakes/fake_stats_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';

FakeStatsRepository _repo() {
  final today = todayInColombia();
  return FakeStatsRepository([
    DayStats(
      day: today,
      created: 12,
      completed: 7,
      cancelled: 3,
      unanswered: 1,
      uniqueClients: 9,
      byHour: [for (var h = 0; h < 24; h++) h % 5],
    ),
    DayStats(
      day: DateTime(today.year, today.month, today.day - 1),
      created: 5,
      completed: 5,
    ),
  ]);
}

Widget _app(FakeStatsRepository repo) => Provider<StatsRepository>.value(
  value: repo,
  child: ScreenUtilInit(
    designSize: const Size(390, 844),
    builder: (_, _) => MaterialApp(
      theme: AppThemeConfig.lightTheme,
      home: const AdminStatsScreen(),
    ),
  ),
);

void main() {
  setUpAll(setupFirebaseForTests);

  test('tope redondo del eje', () {
    expect(roundAxisTop(0), 4);
    expect(roundAxisTop(7), 10);
    expect(roundAxisTop(13), 20);
    expect(roundAxisTop(48), 50);
    expect(roundAxisTop(120), 200);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('panel de estadísticas sin desbordes a ${width.toInt()} px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(_repo()));
      await tester.pump();
      expect(find.text('Hoy'), findsWidgets);
      expect(find.text('12'), findsWidgets); // creadas hoy
      expect(find.text('58%'), findsOneWidget); // 7 de 12
      expect(tester.takeException(), isNull);

      // Tocar el día anterior lo elige.
      await tester.tap(find.bySemanticsLabel(RegExp(r': 5 creadas')).first);
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('cambiar a 30 días vuelve a hoy', (tester) async {
    final repo = _repo();
    await tester.pumpWidget(_app(repo));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel(RegExp(r': 5 creadas')).first);
    await tester.pump();
    await tester.tap(find.text('Últimos 30 días'));
    await tester.pump();
    await tester.pump();
    expect(repo.requested, [7, 30]);
    expect(find.text('58%'), findsOneWidget);
  });

  testWidgets('sin datos avisa; si falla, Reintentar', (tester) async {
    await tester.pumpWidget(_app(FakeStatsRepository()));
    await tester.pump();
    expect(find.textContaining('Todavía no hay solicitudes'), findsOneWidget);

    final failing = FakeStatsRepository()..fail = true;
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_app(failing));
    await tester.pump();
    expect(find.text('No se pudieron cargar las estadísticas'), findsOneWidget);
    expect(find.text('Reintentar'), findsOneWidget);
  });
}
