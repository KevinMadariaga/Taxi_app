import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/ui/driver_earnings/view_models/driver_earnings_view_model.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';

/// [hour] de Colombia.
Trip _trip(int month, int day, int hour, double fare) => Trip(
  id: '$month-$day-$hour',
  status: 'completado',
  fare: fare,
  finishedAt: DateTime.utc(2026, month, day, hour + 5),
);

void main() {
  late DriverEarningsViewModel vm;

  // Miércoles 2 de diciembre: su semana empieza el lunes 30 de noviembre.
  setUp(() async {
    vm = DriverEarningsViewModel(
      auth: FakeAuthRepository(currentUserId: 'd1'),
      trips: FakeTripRepository()
        ..history = TripHistory([
          _trip(12, 2, 22, 9000),
          _trip(12, 2, 7, 5000),
          _trip(12, 2, 7, 6000),
          _trip(11, 30, 10, 4000),
          _trip(12, 20, 10, 3000),
          const Trip(id: 'sin fecha', status: 'completado', fare: 99),
        ], isComplete: true),
      now: () => DateTime.utc(2026, 12, 2, 20),
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
  });

  test('lee desde la primera semana del año', () async {
    final trips = FakeTripRepository();
    final vm = DriverEarningsViewModel(
      auth: FakeAuthRepository(currentUserId: 'd1'),
      trips: trips,
      now: () => DateTime.utc(2026, 12, 2, 20),
    );
    addTearDown(vm.dispose);
    // El 1 de enero de 2026 es jueves.
    expect(trips.historyRequests.single, DateTime.utc(2025, 12, 29, 5));
  });

  test('día: total, franjas y mejor hora', () {
    expect(vm.total, (trips: 3, earned: 20000.0));
    expect(vm.inShift(Shift.morning), (trips: 2, earned: 11000.0));
    expect(vm.inShift(Shift.night), (trips: 1, earned: 9000.0));
    expect(vm.inShift(Shift.dawn).trips, 0);
    expect(vm.bestHour, 7);
    vm.setDay(DateTime(2026, 12));
    expect(vm.bestHour, isNull);
  });

  test('semana: completa aunque empiece en el mes anterior', () {
    vm.setPeriod(EarningsPeriod.week);
    expect(vm.weekStarts.first, DateTime(2026, 11, 30));
    expect(vm.week, 0);
    expect(
      [for (final d in vm.weekDays) d.earnings.trips],
      [
        1, 0, 3, 0, 0, 0, 0, //
      ],
    );
    expect(vm.total, (trips: 4, earned: 24000.0));
  });

  test('mes: las semanas suman lo del mes', () {
    vm.setPeriod(EarningsPeriod.month);
    expect(vm.total, (trips: 4, earned: 23000.0));
    expect([for (final w in vm.monthWeeks) w.trips], [3, 0, 1, 0, 0]);
    vm.openWeek(2);
    expect(vm.period, EarningsPeriod.week);
    expect(vm.total.trips, 1);
    vm.setMonth(11);
    expect(vm.weekStarts.last, DateTime(2026, 11, 30));
  });
}
