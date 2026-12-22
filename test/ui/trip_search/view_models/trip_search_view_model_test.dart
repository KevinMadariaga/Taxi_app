import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/domain/models/connected_driver.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/trip_search.dart';
import 'package:taxi_app/ui/trip_search/view_models/trip_search_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeTripRequestRepository trips;
  late FakeDriverPresenceRepository presence;
  late FakeTripAlertsRepository alerts;
  late FakeSessionRepository session;
  late TripSearchViewModel vm;
  late List<String> assigned;
  late List<String> ended;

  const pickup = Coordinates(8.24, -73.35);

  TripSearch search({
    String status = SolicitudEstado.buscando,
    List<Counteroffer> offers = const [],
    bool notify = false,
  }) => TripSearch(
    status: status,
    fare: 9000,
    vehicle: VehicleType.carro,
    destination: const Coordinates(8.26, -73.37),
    offers: offers,
    notifyWhenFound: notify,
  );

  Counteroffer offer(String id, double fare) =>
      Counteroffer(driverId: id, driverName: id, fare: fare);

  setUp(() {
    trips = FakeTripRequestRepository();
    presence = FakeDriverPresenceRepository();
    alerts = FakeTripAlertsRepository();
    session = FakeSessionRepository();
    assigned = [];
    ended = [];
    vm = TripSearchViewModel(
      requestId: 's1',
      trips: trips,
      presence: presence,
      alerts: alerts,
      session: session,
      routes: FakeRouteRepository(),
      location: FakeLocationRepository(),
      auth: FakeAuthRepository(),
      pickup: pickup,
    );
  });

  tearDown(() => vm.dispose());

  void start() => vm.start(
    onAssigned: () async => assigned.add('s1'),
    onEnded: (status) async => ended.add(status),
  );

  group('seguimiento de la solicitud', () {
    test('guarda la solicitud activa y traza la ruta', () async {
      start();
      trips.emit(search());
      await pumpEventQueue();
      expect(session.activeTrip, 's1');
      expect(vm.fare, 9000);
      expect(vm.route, isNotEmpty);
    });

    for (final status in [
      SolicitudEstado.cancelado,
      SolicitudEstado.sinRespuesta,
      SolicitudEstado.completado,
    ]) {
      test('"$status" sale una sola vez y no va al viaje', () async {
        start();
        trips.emit(search(status: status));
        await pumpEventQueue();
        trips.emit(search(status: SolicitudEstado.sinRespuesta));
        await pumpEventQueue();
        expect(ended, [status]);
        expect(assigned, isEmpty);
      });
    }

    test('documento borrado cuenta como cancelado', () async {
      start();
      trips.emit(null);
      await pumpEventQueue();
      expect(ended, [SolicitudEstado.cancelado]);
    });

    test(
      'asignado va al viaje, avisa, y un completado después no saca',
      () async {
        start();
        trips.emit(search(status: SolicitudEstado.asignado));
        await pumpEventQueue();
        trips.emit(search(status: SolicitudEstado.completado));
        await pumpEventQueue();
        expect(assigned, ['s1']);
        expect(ended, isEmpty);
        expect(alerts.alerts, contains('asignado'));
      },
    );

    test('un fallo al salir no re-arma la salida', () async {
      var calls = 0;
      vm.start(
        onAssigned: () async {},
        onEnded: (_) async {
          calls++;
          throw StateError('la salida falló');
        },
      );
      trips.emit(search(status: SolicitudEstado.cancelado));
      await pumpEventQueue();
      trips.emit(search(status: SolicitudEstado.sinRespuesta));
      await pumpEventQueue();
      expect(calls, 1);
    });
  });

  group('contraofertas', () {
    test('más barata primero y un solo aviso por tanda', () async {
      start();
      trips.emit(search(offers: [offer('a', 9000), offer('b', 8000)]));
      await pumpEventQueue();
      trips.emit(search(offers: [offer('a', 9000), offer('b', 8000)]));
      await pumpEventQueue();
      expect(vm.offers.map((o) => o.driverId), ['b', 'a']);
      expect(alerts.alerts, ['contraofertas:2']);
    });

    test('rechazada no vuelve, pero otro precio del mismo sí', () async {
      start();
      trips.emit(search(offers: [offer('a', 9000)]));
      await pumpEventQueue();
      await vm.rejectOffer.execute('a');
      expect(trips.calls, ['rechazar:a']);
      trips.emit(search(offers: [offer('a', 9000)]));
      await pumpEventQueue();
      expect(vm.offers, isEmpty);
      trips.emit(search(offers: [offer('a', 8500)]));
      await pumpEventQueue();
      expect(vm.offers.single.fare, 8500);
    });

    test('editar oferta escribe solo lo que cambió', () async {
      start();
      trips.emit(search());
      await pumpEventQueue();
      expect(vm.fareFor(VehicleType.carro), '9000');
      await vm.editOffer.execute((vehicle: VehicleType.carro, digits: '9.000'));
      expect(trips.calls, isEmpty);
      await vm.editOffer.execute((vehicle: VehicleType.moto, digits: '7.500'));
      expect(trips.calls, ['vehiculo:moto', 'valor:7500']);
    });

    test('la pantalla abierta silencia el push del mismo viaje', () {
      start();
      expect(alerts.openScreens, ['s1']);
      vm.dispose();
      expect(alerts.openScreens, isEmpty);
      vm = TripSearchViewModel(
        requestId: 's1',
        trips: trips,
        presence: presence,
        alerts: alerts,
        session: session,
        routes: FakeRouteRepository(),
        location: FakeLocationRepository(),
        auth: FakeAuthRepository(),
      );
    });

    test('aceptar escribe en el repositorio', () async {
      start();
      await vm.acceptOffer.execute('a');
      expect(trips.calls, ['aceptar:a']);
      expect(vm.acceptOffer.completed, isTrue);
    });

    test('la oferta ya no se puede aceptar: sale de la lista y se dice '
        'claro', () async {
      start();
      trips.emit(search(offers: [offer('a', 9000), offer('b', 8000)]));
      await pumpEventQueue();
      trips.writeResult = const Result.error(OfferUnavailableException());
      await vm.acceptOffer.execute('a');
      expect(vm.offers.map((o) => o.driverId), ['b']);
      expect(
        vm.acceptOfferError,
        'Esa oferta ya no está disponible. Elige otra o espera más ofertas.',
      );
      trips.writeResult = Result.error(Exception('x'));
      await vm.acceptOffer.execute('b');
      expect(vm.acceptOfferError, 'No se pudo aceptar la oferta.');
    });
  });

  group('conductores activos', () {
    test('solo cuentan los vistos hace menos de 30 min', () async {
      start();
      final now = DateTime.now();
      presence.emit([
        ConnectedDriver(
          id: 'a',
          position: pickup,
          isMoto: true,
          // Minimizó la app: sigue conectado y a la vista.
          seenAt: now.subtract(const Duration(minutes: 29)),
        ),
        ConnectedDriver(
          id: 'b',
          position: pickup,
          isMoto: false,
          seenAt: now.subtract(const Duration(minutes: 31)),
        ),
      ]);
      await pumpEventQueue();
      expect(vm.driversLoaded, isTrue);
      expect(vm.activeDrivers.single.isMoto, isTrue);
    });

    test('stopTracking deja de escuchar conductores', () {
      start();
      expect(presence.hasListener, isTrue);
      vm.stopTracking();
      expect(presence.hasListener, isFalse);
    });
  });

  // Lo que mantiene viva la búsqueda es que el cliente CONTESTE, no el reloj.
  group('hitos del contador', () {
    const first = TripSearchViewModel.firstSuggestionSeconds;
    const next = TripSearchViewModel.suggestionIntervalSeconds;
    const silence = TripSearchViewModel.unansweredCancelSeconds;

    test('propone cambiar la oferta a los 3 min, con aviso', () {
      fakeAsync((async) {
        start();
        async.elapse(const Duration(seconds: first - 1));
        expect(vm.pendingEvent, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(vm.pendingEvent, SearchEvent.suggestNewOffer);
        expect(alerts.alerts, ['proponer']);
      });
    });

    test('sin respuesta, 5 min después cancela', () {
      fakeAsync((async) {
        start();
        async.elapse(const Duration(seconds: first));
        vm
          ..consumeEvent()
          ..suggestionShown();
        async.elapse(const Duration(seconds: silence - 1));
        expect(vm.pendingEvent, isNull);
        async.elapse(const Duration(seconds: 1));
        expect(vm.pendingEvent, SearchEvent.cancelForInactivity);
      });
    });

    test('si el diálogo nunca se mostró, no cancela: reagenda', () {
      fakeAsync((async) {
        start();
        async.elapse(const Duration(seconds: first));
        vm.consumeEvent();
        async.elapse(const Duration(seconds: silence + 60));
        expect(vm.pendingEvent, SearchEvent.suggestNewOffer);
      });
    });

    test('responder siempre mantiene la búsqueda viva', () {
      fakeAsync((async) {
        start();
        for (var round = 0; round < 4; round++) {
          async.elapse(Duration(seconds: round == 0 ? first : next));
          expect(vm.pendingEvent, SearchEvent.suggestNewOffer);
          vm
            ..consumeEvent()
            ..suggestionShown()
            ..suggestionAnswered();
        }
        expect(vm.pendingEvent, isNull);
        expect(vm.seconds, first + next * 3);
      });
    });

    test('markEnded corta los hitos', () {
      fakeAsync((async) {
        start();
        async.elapse(const Duration(seconds: first));
        vm
          ..consumeEvent()
          ..suggestionShown()
          ..markEnded();
        async.elapse(const Duration(seconds: silence + first));
        expect(vm.pendingEvent, isNull);
      });
    });

    test('avisa a los listeners en el MISMO tick del hito', () {
      fakeAsync((async) {
        final seen = <int>[];
        vm.addListener(() {
          if (vm.pendingEvent == SearchEvent.suggestNewOffer) {
            seen.add(vm.seconds);
          }
        });
        start();
        async.elapse(const Duration(seconds: first));
        expect(seen.first, first);
      });
    });
  });

  test('cancelar marca la búsqueda para que su aviso no se acumule', () async {
    await vm.cancel.execute();
    expect(alerts.alerts, ['cancelada']);
  });

  group('abandono de la app', () {
    test('6 min en segundo plano cancela y avisa', () {
      fakeAsync((async) {
        start();
        vm.onLifecycle(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 5, seconds: 59));
        expect(trips.calls, isEmpty);
        async.elapse(const Duration(seconds: 1));
        async.flushMicrotasks();
        expect(trips.calls, ['inactividad']);
        expect(alerts.alerts, contains('inactividad'));
      });
    });

    test('volver antes de 6 min no cancela', () {
      fakeAsync((async) {
        start();
        vm.onLifecycle(AppLifecycleState.paused);
        async.elapse(const Duration(minutes: 3));
        vm.onLifecycle(AppLifecycleState.resumed);
        async.elapse(const Duration(minutes: 10));
        expect(trips.calls, isEmpty);
      });
    });

    test('cerrar la app cancela a los 2 s', () {
      fakeAsync((async) {
        start();
        vm.onLifecycle(AppLifecycleState.detached);
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        expect(trips.calls, ['inactividad']);
      });
    });

    test('si un conductor aceptó antes, no avisa cancelación', () async {
      trips.inactivityResult = const Result.ok(SolicitudEstado.asignado);
      expect(await vm.cancelForInactivity(), SolicitudEstado.asignado);
      expect(alerts.alerts, isEmpty);
    });

    test('con "Avísame" salir de la app ya no cancela', () {
      fakeAsync((async) {
        start();
        trips.emit(search(notify: true));
        async.flushMicrotasks();
        vm.enableNotify.execute();
        async.flushMicrotasks();
        expect(session.activeTrip, isNull);
        vm.onLifecycle(AppLifecycleState.detached);
        async.elapse(const Duration(seconds: 5));
        expect(trips.calls, ['aviso']);
      });
    });
  });
}
