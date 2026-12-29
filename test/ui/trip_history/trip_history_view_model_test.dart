import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/ui/trip_history/view_models/trip_history_view_model.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_location_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';

/// Miércoles 16 de diciembre, 11:30 p. m. en Colombia (ya es 17 en UTC).
final _now = DateTime.utc(2026, 12, 17, 4, 30);

Trip _trip(String id, DateTime? colombia) => Trip(
  id: id,
  status: 'completado',
  finishedAt: colombia == null
      ? null
      : DateTime.utc(
          colombia.year,
          colombia.month,
          colombia.day,
          colombia.hour + 5,
        ),
);

void main() {
  late FakeTripRepository trips;

  setUp(() {
    trips = FakeTripRepository();
  });

  Future<TripHistoryViewModel> open({
    bool asDriver = true,
    String? userId = 'u1',
  }) async {
    final vm = TripHistoryViewModel(
      auth: FakeAuthRepository(currentUserId: userId),
      trips: trips,
      location: FakeLocationRepository(address: 'Calle 9'),
      asDriver: asDriver,
      now: () => _now,
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
    return vm;
  }

  for (final asDriver in [true, false]) {
    test(
      '${asDriver ? 'conductor' : 'cliente'}: filtra por días de Colombia; sin fecha, solo en Todos',
      () async {
        trips.history = TripHistory([
          _trip('hoy', DateTime(2026, 12, 16, 22)),
          _trip('ayer', DateTime(2026, 12, 15, 23)),
          _trip('lunes', DateTime(2026, 12, 14)),
          _trip('domingo', DateTime(2026, 12, 13, 23)),
          _trip('sin fecha', null),
        ], isComplete: true);
        final vm = await open(asDriver: asDriver);
        List<String> ids(HistoryRange range) {
          vm.setRange(range);
          return [for (final trip in vm.visibleTrips) trip.id];
        }

        expect(vm.range, HistoryRange.today);
        expect(ids(HistoryRange.today), ['hoy']);
        expect(ids(HistoryRange.yesterday), ['ayer']);
        expect(ids(HistoryRange.week), ['hoy', 'ayer', 'lunes']);
        vm.setRange(HistoryRange.all);
        await pumpEventQueue();
        expect(vm.visibleTrips, hasLength(5));
      },
    );

    test(
      '${asDriver ? 'conductor' : 'cliente'}: lee solo la semana hasta que elige Todos',
      () async {
        final vm = await open(asDriver: asDriver);
        // Lunes 14, medianoche de Colombia.
        final monday = DateTime.utc(2026, 12, 14, 5);
        expect(trips.historyRequests, [monday]);
        vm.setRange(HistoryRange.week);
        expect(trips.historyRequests, hasLength(1));
        vm.setRange(HistoryRange.all);
        expect(vm.trips, isNull);
        await pumpEventQueue();
        expect(trips.historyRequests.last, isNull);
        vm.setRange(HistoryRange.today);
        vm.setRange(HistoryRange.all);
        expect(trips.historyRequests, hasLength(2));
      },
    );
  }

  test('un lunes también trae los de ayer', () async {
    final vm = TripHistoryViewModel(
      auth: FakeAuthRepository(currentUserId: 'u1'),
      trips: trips,
      location: FakeLocationRepository(),
      asDriver: true,
      now: () => DateTime.utc(2026, 12, 14, 20),
    );
    addTearDown(vm.dispose);
    expect(trips.historyRequests.single, DateTime.utc(2026, 12, 13, 5));
  });

  test('sin red y sin copia, o sin sesión: error y no "sin viajes"', () async {
    trips.history = const TripHistory([], isComplete: false);
    final vm = await open();
    expect(vm.failed, isTrue);
    trips.history = const TripHistory([], isComplete: true);
    vm.retry();
    await pumpEventQueue();
    expect(vm.failed, isFalse);
    expect(vm.trips, isEmpty);

    expect((await open(userId: null)).failed, isTrue);
  });

  test('un viaje viejo sin dirección la busca por el punto', () async {
    final vm = await open();
    const withPoint = Trip(
      id: 'a',
      status: 'completado',
      destination: Coordinates(4, -74),
    );
    expect(await vm.destinationOf(withPoint), 'Calle 9');
    expect(await vm.destinationOf(_trip('b', null)), 'Destino no disponible');
  });
}
