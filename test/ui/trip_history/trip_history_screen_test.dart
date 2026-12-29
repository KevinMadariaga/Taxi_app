import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/data/repositories/trip/trip_repository.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/driver_comments/widgets/driver_comments_screen.dart';
import 'package:taxi_app/ui/trip_history/widgets/trip_history_card.dart';
import 'package:taxi_app/ui/trip_history/widgets/trip_history_screen.dart';

import '../../../testing/fakes/fake_trip_repository.dart';
import '../../test_helpers/firebase_test_setup.dart';
import '../../test_helpers/pump_screen.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeTripRepository trips;

  setUp(() {
    trips = FakeTripRepository()
      ..history = TripHistory([
        Trip(
          id: 'v1',
          status: 'completado',
          destinationAddress: 'Terminal de transportes de Ocaña, carrera 12',
          client: const TripParty(id: 'c', name: 'Ana María Pérez'),
          driver: const TripParty(id: 'd', name: 'Juan Gómez', plate: 'ABC123'),
          fare: 1250000,
          paymentMethod: 'Nequi',
          finishedAt: DateTime.now(),
          ratingByClient: const TripRating(4, 'Muy amable y puntual'),
        ),
      ], isComplete: true);
  });

  // La pantalla de ganancias se abre con otra ruta: el repositorio va encima.
  Future<void> pump(
    WidgetTester tester,
    Widget screen, [
    ({Size size, double scale, bool dark}) variant = const (
      size: Size(390, 844),
      scale: 1.0,
      dark: false,
    ),
  ]) => ScreenFakes().pump(
    tester,
    Provider<TripRepository>.value(
      value: trips,
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => screen),
      ),
    ),
    variant: variant,
  );

  testWidgets('avisa que pueden faltar viajes hasta que responde el servidor', (
    tester,
  ) async {
    const notice = 'Actualizando: pueden faltar viajes';
    trips.history = TripHistory(trips.history.trips, isComplete: false);
    await pump(tester, const DriverCommentsScreen());
    expect(find.text(notice), findsOneWidget);
    expect(find.text('Muy amable y puntual'), findsOneWidget);
  });

  testWidgets('sin el aviso cuando ya llegaron todos', (tester) async {
    await pump(tester, const DriverCommentsScreen());
    expect(find.text('Actualizando: pueden faltar viajes'), findsNothing);
  });

  testWidgets('conductor sin viajes esta semana: conserva los filtros', (
    tester,
  ) async {
    trips.history = const TripHistory([], isComplete: true);
    await pump(tester, const TripHistoryScreen(asDriver: true));
    expect(find.text('Sin viajes en este rango'), findsOneWidget);
    await tapText(tester, 'Todos');
    expect(find.text('Sin viajes registrados'), findsOneWidget);
  });

  for (final v in screenVariants) {
    testWidgets('cliente: los de hoy, de 10 en 10, a $v', (tester) async {
      final now = DateTime.now();
      trips.history = TripHistory([
        for (var i = 1; i <= 12; i++)
          Trip(
            id: 'h$i',
            status: 'completado',
            destinationAddress: 'Calle $i',
            fare: 8000,
            finishedAt: now,
          ),
        Trip(
          id: 'viejo',
          status: 'completado',
          destinationAddress: 'Hace un mes',
          finishedAt: now.subtract(const Duration(days: 30)),
        ),
      ], isComplete: true);
      await pump(tester, const TripHistoryScreen(asDriver: false), v);
      expect(find.byType(TripHistoryCard), findsNWidgets(10));
      expect(find.text('1 a 10 de 12'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byTooltip('10 siguientes'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('10 siguientes'));
      await tester.pumpAndSettle();
      expect(find.byType(TripHistoryCard), findsNWidgets(2));

      // Otro filtro vuelve a la primera página.
      await tapText(tester, 'Todos');
      expect(find.text('1 a 10 de 13'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('"Ver ganancias" mide lo de su texto, no toda la pantalla', (
    tester,
  ) async {
    await pump(tester, const TripHistoryScreen(asDriver: true));
    final button = tester.getSize(
      find.widgetWithText(AppButton, 'Ver ganancias'),
    );
    expect(button.width, lessThan(320));
  });

  for (final v in screenVariants) {
    final name =
        '${v.size.width.toInt()} ×${v.scale}${v.dark ? ' en oscuro' : ''}';

    testWidgets('conductor: historial, detalle y ganancias a $name', (
      tester,
    ) async {
      await pump(tester, const TripHistoryScreen(asDriver: true), v);
      expect(find.text(r'$1.250.000'), findsWidgets);
      expect(tester.takeException(), isNull);

      await tapText(tester, 'Terminal de transportes de Ocaña, carrera 12');
      expect(find.text('Ana María Pérez'), findsOneWidget);
      expect(find.text('4.0 / 5'), findsOneWidget);
      expect(tester.takeException(), isNull);
      Navigator.of(tester.element(find.text('4.0 / 5'))).pop();
      await tester.pumpAndSettle();

      await tapText(tester, 'Ver ganancias');
      expect(find.text('1 viaje hoy'), findsOneWidget);
      expect(find.textContaining('Mejor hora'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Mes');
      expect(find.text('Viajes por semana'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tapText(tester, 'Semana');
      expect(find.text('Ganado semana'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Vie'));
      await tester.tap(find.text('Vie'));
      await tester.pumpAndSettle();
      expect(find.text('Cerrar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('comentarios a $name', (tester) async {
      await pump(tester, const DriverCommentsScreen(), v);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Muy amable y puntual'), findsOneWidget);
      expect(find.text('1 comentario de pasajeros'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('el cliente ve al conductor, con filtros y sin ganancias', (
    tester,
  ) async {
    await pump(tester, const TripHistoryScreen(asDriver: false));
    expect(find.text('Hoy'), findsOneWidget);
    expect(find.text('Esta semana'), findsOneWidget);
    expect(find.text('Ganado'), findsNothing);
    expect(find.text('Ver ganancias'), findsNothing);
    await tapText(tester, 'Terminal de transportes de Ocaña, carrera 12');
    expect(find.text('Juan Gómez'), findsOneWidget);
  });

  testWidgets('el cancelado en ruta sale marcado y no suma a lo ganado', (
    tester,
  ) async {
    trips.history = TripHistory([
      ...trips.history.trips,
      Trip(
        id: 'v2',
        status: 'cancelado',
        cancelledOnRoute: true,
        destinationAddress: 'Parque principal',
        fare: 8000,
        finishedAt: DateTime.now(),
      ),
    ], isComplete: true);
    await pump(tester, const TripHistoryScreen(asDriver: true));
    expect(find.text('Cancelado en ruta'), findsOneWidget);
    expect(find.text(r'$8.000'), findsOneWidget);
    // El resumen: un viaje y solo lo del completado.
    expect(find.text('1'), findsOneWidget);
    expect(find.text(r'$1.258.000'), findsNothing);
  });

  testWidgets('sin red y sin viajes esta semana: quedan los filtros', (
    tester,
  ) async {
    trips.history = const TripHistory([], isComplete: false);
    await pump(tester, const TripHistoryScreen(asDriver: false));
    expect(find.text('No se pudo cargar'), findsOneWidget);

    trips.history = TripHistory([
      Trip(
        id: 'viejo',
        status: 'completado',
        destinationAddress: 'Hace un mes',
        finishedAt: DateTime.now().subtract(const Duration(days: 30)),
      ),
    ], isComplete: false);
    await tapText(tester, 'Todos');
    expect(find.text('Hace un mes'), findsOneWidget);
  });

  testWidgets('sin viajes lo dice', (tester) async {
    trips.history = const TripHistory([], isComplete: true);
    await pump(tester, const TripHistoryScreen(asDriver: false));
    expect(find.text('Sin viajes en este rango'), findsOneWidget);
    await tapText(tester, 'Todos');
    expect(find.text('Sin viajes registrados'), findsOneWidget);
  });

  testWidgets('si falla, deja reintentar', (tester) async {
    trips.fail = true;
    await pump(tester, const TripHistoryScreen(asDriver: true));
    expect(find.text('No se pudo cargar'), findsOneWidget);
    trips.fail = false;
    await tapText(tester, 'Reintentar');
    expect(find.text(r'$1.250.000'), findsWidgets);
  });
}
