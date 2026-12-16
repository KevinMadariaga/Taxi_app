import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/theme/app_theme.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/ui/client_home/widgets/pending_trip_banner.dart';

void main() {
  late ValueNotifier<List<PendingTrip>> trips;
  late List<String> events;

  setUp(() {
    trips = ValueNotifier(const []);
    events = [];
  });

  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, _) => MaterialApp(
        theme: AppThemeConfig.lightTheme,
        home: Scaffold(
          body: ValueListenableBuilder(
            valueListenable: trips,
            builder: (_, value, _) => PendingTripBanner(
              trips: value,
              onDriverFound: (id) => events.add('abrir $id'),
              onView: (id) => events.add('ver $id'),
              onCancel: (trip) => events.add('cancelar ${trip.id}'),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('programado y búsqueda con aviso, a 320', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    trips.value = [
      PendingTrip(
        id: 'p1',
        kind: PendingTripKind.scheduled,
        destination: 'Parque principal de Ocaña',
        scheduledFor: DateTime.now().add(const Duration(hours: 2)),
      ),
      const PendingTrip(id: 'b1', kind: PendingTripKind.searching),
    ];
    await pump(tester);
    expect(find.textContaining('Viaje programado'), findsOneWidget);
    expect(find.text('Parque principal de Ocaña'), findsOneWidget);
    await tester.tap(find.byTooltip('Cancelar viaje').first);
    await tester.tap(find.text('Seguimos buscando tu conductor'));
    expect(events, ['cancelar p1', 'ver b1']);
    expect(tester.takeException(), isNull);
  });

  group('el conductor acepta con algo encima del inicio', () {
    Future<void> check(
      WidgetTester tester,
      void Function(BuildContext) cover,
    ) async {
      await pump(tester);
      final home = tester.element(find.byType(PendingTripBanner));
      cover(home);
      await tester.pumpAndSettle();
      trips.value = const [
        PendingTrip(id: 'v1', kind: PendingTripKind.driverFound),
      ];
      await tester.pumpAndSettle();
      expect(events, isEmpty, reason: 'con algo encima no navega');

      Navigator.of(home).pop();
      await tester.pumpAndSettle();
      expect(events, ['abrir v1'], reason: 'se abre al volver al inicio');

      cover(home);
      await tester.pumpAndSettle();
      Navigator.of(home).pop();
      await tester.pumpAndSettle();
      expect(events, ['abrir v1'], reason: 'una sola vez');
    }

    testWidgets('una hoja (la campana)', (tester) async {
      await check(
        tester,
        (c) => showModalBottomSheet<void>(
          context: c,
          builder: (_) => const SizedBox(height: 100),
        ),
      );
    });

    testWidgets('otra pantalla', (tester) async {
      await check(
        tester,
        (c) => Navigator.of(
          c,
        ).push(MaterialPageRoute<void>(builder: (_) => const Scaffold())),
      );
    });
  });

  test('texto de la fecha', () {
    final now = DateTime(2026, 11, 7, 12);
    String text(DateTime date) => scheduledDateText(date, now);
    expect(text(DateTime(2026, 11, 7, 15, 30)), 'Hoy, 3:30 p. m.');
    expect(text(DateTime(2026, 11, 8, 0, 15)), 'Mañana, 12:15 a. m.');
    expect(text(DateTime(2026, 11, 10, 9)), 'mar 10 nov, 9:00 a. m.');
  });
}
