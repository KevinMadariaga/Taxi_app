import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/trip_history.dart';
import 'package:taxi_app/ui/core/completed_trips_view_model.dart';
import 'package:taxi_app/ui/driver_comments/view_models/driver_comments_view_model.dart';

import '../../../testing/fakes/fake_auth_repository.dart';
import '../../../testing/fakes/fake_trip_repository.dart';

Trip _rated(String id, double stars, String comment, [DateTime? date]) => Trip(
  id: id,
  status: 'completado',
  finishedAt: DateTime(2026, 9),
  ratingByClient: TripRating(stars, comment, date),
);

void main() {
  test('solo viajes con comentario, del más reciente al más viejo', () async {
    final trips = FakeTripRepository()
      ..history = TripHistory([
        _rated('a', 5, 'bien'),
        _rated('b', 4, ''),
        _rated('c', 3, 'regular', DateTime(2026, 10)),
      ], isComplete: true);
    final vm = DriverCommentsViewModel(
      auth: FakeAuthRepository(currentUserId: 'd1'),
      trips: trips,
    );
    addTearDown(vm.dispose);
    await pumpEventQueue();
    expect([for (final t in vm.comments) t.id], ['c', 'a']);
  });

  test('el promedio solo cuenta los que tienen estrellas', () {
    expect(
      averageStars([
        _rated('a', 5, 'x'),
        _rated('b', 4, ''),
        _rated('c', 0, 'y'),
      ]),
      (average: 4.5, count: 2),
    );
    expect(averageStars(const []), (average: 0.0, count: 0));
  });

  test('del pasajero, solo el primer nombre', () {
    Trip trip(String name) => Trip(
      id: 'a',
      status: '',
      client: TripParty(name: name),
    );
    expect(DriverCommentsViewModel.passengerOf(trip(' Ana María ')), 'Ana');
    expect(DriverCommentsViewModel.passengerOf(trip('')), 'Pasajero');
  });
}
