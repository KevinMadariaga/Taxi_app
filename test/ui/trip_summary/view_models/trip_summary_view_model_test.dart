import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/ui/trip_summary/view_models/trip_summary_view_model.dart';

import '../../../../testing/fakes/fake_app_feedback_repository.dart';
import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';

const _done = Trip(id: 'v1', status: 'completado', fare: 11000);

void main() {
  late FakeTripRepository trips;
  late FakeTripAlertsRepository alerts;
  late FakeWalletRepository wallet;

  TripSummaryViewModel build({required bool asDriver, bool pending = false}) {
    final vm = TripSummaryViewModel(
      tripId: 'v1',
      asDriver: asDriver,
      pending: pending,
      trips: trips,
      alerts: alerts,
      feedback: FakeAppFeedbackRepository(),
      auth: FakeAuthRepository(currentUserId: 'u1'),
      wallet: wallet,
    )..start();
    addTearDown(vm.dispose);
    return vm;
  }

  setUp(() {
    trips = FakeTripRepository();
    alerts = FakeTripAlertsRepository();
    wallet = FakeWalletRepository();
  });

  test('el conductor recibe la comisión cuando el servidor la cobra', () async {
    final vm = build(asDriver: true);
    await pumpEventQueue();
    expect(vm.commission, isNull);
    wallet.emitCommission(
      'v1',
      const WalletMovement(
        id: 'comision_v1',
        type: WalletMovementType.commission,
        amount: -600,
        balanceAfter: 9400,
        tripFare: 6000,
      ),
    );
    await pumpEventQueue();
    expect(vm.commission?.amount, -600);

    final client = build(asDriver: false);
    await pumpEventQueue();
    expect(client.commission, isNull);
  });

  test(
    'cliente: estrellas obligatorias y comentario si son menos de 3',
    () async {
      final vm = build(asDriver: false);
      trips.emit(_done);
      await pumpEventQueue();
      expect(alerts.alerts, ['terminado']);
      expect(vm.canSubmit, isFalse);

      vm.setStars(2);
      expect(vm.validate(), isFalse);
      expect(vm.commentMissing, isTrue);
      vm.setComment('  Tomó otra ruta ');
      expect(vm.commentMissing, isFalse);
      expect(vm.validate(), isTrue);
      await vm.submit.execute();
      expect(trips.ratings.single, (
        stars: 2.0,
        comment: 'Tomó otra ruta',
        asDriver: false,
      ));
    },
  );

  test('calificar después no repite el aviso de que terminó', () {
    build(asDriver: true, pending: true);
    build(asDriver: false, pending: true);
    expect(alerts.alerts, isEmpty);
  });

  test('el comentario no se guarda si al final le puso 3 o más', () async {
    final vm = build(asDriver: false)
      ..setStars(1)
      ..setComment('Mal')
      ..setStars(5);
    expect(vm.validate(), isTrue);
    await vm.submit.execute();
    expect(trips.ratings.single.comment, '');
  });

  test('conductor: sin estrellas no puede enviar', () async {
    final vm = build(asDriver: true);
    expect(vm.canSubmit, isFalse);
    expect(vm.validate(), isFalse);
    vm.setStars(4);
    expect(vm.validate(), isTrue);
    await vm.submit.execute();
    expect(trips.ratings.single.asDriver, isTrue);
  });

  test('conductor que ya calificó: no se reescribe', () async {
    final vm = build(asDriver: true);
    trips.emit(
      const Trip(
        id: 'v1',
        status: 'completado',
        ratingByClient: TripRating(1),
        ratingByDriver: TripRating(4),
      ),
    );
    await pumpEventQueue();
    expect(vm.alreadyRated, isTrue);
    expect(vm.canSubmit, isTrue);
    expect(vm.stars, 4);
    await vm.submit.execute();
    expect(trips.ratings, isEmpty);
  });

  test('un cambio del viaje no borra lo que está escribiendo', () async {
    final vm = build(asDriver: false)..setStars(3);
    trips.emit(
      const Trip(id: 'v1', status: 'completado', ratingByClient: TripRating(5)),
    );
    await pumpEventQueue();
    expect(vm.stars, 3);
  });

  test(
    'no carga: se puede reintentar, y ya cargado un corte no lo quita',
    () async {
      final vm = build(asDriver: false);
      trips.emitError(const TripUnavailableException());
      await pumpEventQueue();
      expect(vm.loadFailed, isTrue);

      vm.load();
      expect(vm.loadFailed, isFalse);
      // El documento no existe.
      trips.emit(const Trip(id: 'v1', status: ''));
      await pumpEventQueue();
      expect(vm.loadFailed, isTrue);

      trips.emit(_done);
      await pumpEventQueue();
      expect(vm.loadFailed, isFalse);
      trips.emitError(Exception('red'));
      await pumpEventQueue();
      expect(vm.loadFailed, isFalse);
      expect(vm.trip, _done);
    },
  );
}
