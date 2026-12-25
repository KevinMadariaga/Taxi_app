import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

const _pickup = Coordinates(4.61, -74.07);
const _destination = Coordinates(4.65, -74.05);

Trip _trip(
  String status, {
  Coordinates driver = const Coordinates(4.70, -74.10),
  DateTime? waitingSince,
  bool extended = false,
}) => Trip(
  id: 'v1',
  status: status,
  client: const TripParty(id: 'u1', address: 'Calle 2', position: _pickup),
  driver: TripParty(id: 'c1', name: 'Juan', position: driver),
  destinationAddress: 'Cl. 7',
  destination: _destination,
  waitingSince: waitingSince,
  clientExtendedWait: extended,
);

void main() {
  late FakeTripRepository trips;
  late FakeRouteRepository routes;
  late FakeTripCacheRepository cache;
  late FakeTripAlertsRepository alerts;
  late ClientTripViewModel vm;
  final now = DateTime(2026, 1, 1, 12);

  Future<void> start() async {
    vm = ClientTripViewModel(
      tripId: 'v1',
      trips: trips,
      routes: routes,
      cache: cache,
      alerts: alerts,
      externalApps: FakeExternalAppsRepository(),
      penalties: FakePenaltyRepository(),
      now: () => now,
      chat: TripChatViewModel(
        tripId: 'v1',
        currentUserId: 'u1',
        otherPartyLabel: 'conductor',
        chats: FakeTripChatRepository(),
        alerts: alerts,
      ),
    );
    await vm.init();
  }

  Future<void> emit(Trip trip) async {
    trips.emit(trip);
    await pumpEventQueue();
  }

  // Un fallo de lectura se reporta a Crashlytics.
  setUpAll(setupFirebaseForTests);

  setUp(() {
    trips = FakeTripRepository();
    routes = FakeRouteRepository();
    cache = FakeTripCacheRepository();
    alerts = FakeTripAlertsRepository();
  });

  test(
    'de la recogida al destino: cambia de objetivo y traza otra ruta',
    () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(_trip(SolicitudEstado.asignado));
      expect(vm.target, _pickup.latLng);
      expect(vm.targetAddress, 'Calle 2');
      expect(vm.distanceMeters, greaterThan(0));
      expect(routes.roadTraces, 1);

      // Mismo tramo: no se pide otra ruta.
      await emit(_trip(SolicitudEstado.enCamino));
      expect(routes.roadTraces, 1);

      await emit(_trip(SolicitudEstado.enRuta));
      expect(vm.target, _destination.latLng);
      expect(vm.targetAddress, 'Cl. 7');
      expect(routes.roadTraces, 2);
      expect(cache.route!.points.last, _destination);
      expect(alerts.alerts, contains('progreso:En camino a tu destino'));
    },
  );

  test('el viaje ya no existe: sale y lo olvida; sin red, se queda', () async {
    await start();
    addTearDown(() => vm.dispose());
    trips.emitError(Exception('sin red'));
    await pumpEventQueue();
    expect(vm.shouldExit, isFalse);
    expect(cache.forgotten, isEmpty);
    trips.emitError(const TripUnavailableException());
    await pumpEventQueue();
    expect(vm.shouldExit, isTrue);
    expect(cache.forgotten, ['v1']);
  });

  group('llegada en la pantalla de bloqueo', () {
    Trip arriving(String status, {Coordinates? driver}) => Trip(
      id: 'v1',
      status: status,
      client: const TripParty(id: 'u1', address: 'Calle 2', position: _pickup),
      driver: TripParty(
        id: 'c1',
        name: 'Carlos',
        plate: 'ABC123',
        vehicleModel: 'Spark',
        vehicleColor: 'gris',
        position: driver ?? const Coordinates(4.70, -74.10),
      ),
      destination: _destination,
    );

    test('mientras llega: minutos, distancia, conductor y placa', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(arriving(SolicitudEstado.asignado));
      final alert = vm.progressAlert!;
      expect(alert.title, startsWith('Llega en '));
      expect(alert.title, contains(vm.distanceText));
      expect(alert.body, 'Carlos · Spark gris · ABC123');
      expect(alerts.alerts.last, 'progreso:${alert.title}');
    });

    test('al llegar: placa y código, y sin código cuando se valida', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(arriving(SolicitudEstado.enEspera));
      trips.emitCode(const PickupCode(code: '4821'));
      await pumpEventQueue();
      expect(vm.progressAlert!.title, 'Tu conductor llegó');
      expect(vm.progressAlert!.body, 'Te espera · ABC123 · Código 4821');
      expect(vm.progressAlert!.progress, 1);

      trips.emitCode(const PickupCode(code: '4821', validated: true));
      await pumpEventQueue();
      expect(vm.progressAlert!.body, 'Te espera · ABC123');
    });

    test('con la pantalla bloqueada sigue midiendo con cada punto', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(arriving(SolicitudEstado.asignado));
      final far = vm.distanceMeters!;

      vm.onPaused();
      await emit(
        arriving(
          SolicitudEstado.asignado,
          driver: const Coordinates(4.62, -74.071),
        ),
      );
      expect(vm.distanceMeters, lessThan(far));
    });
  });

  test('cancelar: la penalización, solo a bordo y sin motivo exento', () async {
    await start();
    addTearDown(() => vm.dispose());
    await emit(_trip(SolicitudEstado.asignado));
    await vm.cancel.execute(null);
    expect(trips.penaltyNotified, isFalse);
    await emit(_trip(SolicitudEstado.enRuta));
    await vm.cancel.execute('Problema con el vehículo');
    expect(trips.penaltyNotified, isFalse);
    await vm.cancel.execute('Cambié de planes');
    expect(trips.penaltyNotified, isTrue);
    expect(trips.cancellations.last.reason, 'Cambié de planes');
  });

  test('sin ruta por calle se reintenta con el siguiente punto', () async {
    routes.hasRoad = false;
    await start();
    addTearDown(() => vm.dispose());
    await emit(_trip(SolicitudEstado.asignado));
    expect(vm.remainingRoute.value, isEmpty);

    routes.hasRoad = true;
    await emit(_trip(SolicitudEstado.asignado));
    expect(vm.remainingRoute.value, isNotEmpty);
  });

  test('la ruta guardada da tiempo y distancia antes de la red', () async {
    cache.route = const RouteInfo(
      points: [_pickup, _destination],
      distanceKm: 2.6,
    );
    await start();
    addTearDown(() => vm.dispose());
    expect(vm.loading, isTrue);
    expect(vm.etaText, '6 min');
  });

  test('espera: cuenta desde la hora del servidor y se confirma', () async {
    await start();
    addTearDown(() => vm.dispose());
    await emit(_trip(SolicitudEstado.asignado));
    await emit(
      _trip(
        SolicitudEstado.enEspera,
        waitingSince: now.subtract(const Duration(seconds: 100)),
      ),
    );
    expect(vm.waitingVisible, isTrue);
    expect(vm.waitingSeconds.value, 80);

    trips.fail = true;
    await vm.confirmOnMyWay.execute();
    expect(vm.waitingVisible, isTrue, reason: 'queda abierta para reintentar');
    expect(vm.confirmOnMyWay.error, isTrue);

    trips.fail = false;
    await vm.confirmOnMyWay.execute();
    expect(vm.waitingVisible, isFalse);
    expect(trips.statuses, [SolicitudEstado.enCamino]);
  });

  test('más tiempo: una vez, y la cuenta vuelve a 3:00', () async {
    await start();
    addTearDown(() => vm.dispose());
    await emit(
      _trip(
        SolicitudEstado.enEspera,
        waitingSince: now.subtract(const Duration(seconds: 170)),
      ),
    );
    expect(vm.waitingSeconds.value, 10);
    expect(vm.canExtendWait, isTrue);
    await vm.extendWait.execute();
    expect(trips.extensions, ['cliente']);

    await emit(
      _trip(SolicitudEstado.enEspera, waitingSince: now, extended: true),
    );
    expect(vm.waitingSeconds.value, 180);
    expect(vm.canExtendWait, isFalse);
  });

  test('el código solo se ve entre que se genera y se valida', () async {
    await start();
    addTearDown(() => vm.dispose());
    trips.emitCode(const PickupCode(code: '4827'));
    await pumpEventQueue();
    expect(vm.pickupCode, '4827');
    trips.emitCode(const PickupCode(code: '4827', validated: true));
    await pumpEventQueue();
    expect(vm.pickupCode, isNull);
  });

  test('"está cerca" se avisa una vez, y no con el pasajero a bordo', () async {
    await start();
    addTearDown(() => vm.dispose());
    await emit(_trip(SolicitudEstado.asignado, driver: _pickup));
    await emit(_trip(SolicitudEstado.enCamino, driver: _pickup));
    expect(alerts.alerts.where((a) => a == 'cerca'), hasLength(1));

    vm.dispose();
    alerts.alerts.clear();
    await start();
    await emit(_trip(SolicitudEstado.enRuta, driver: _pickup));
    expect(alerts.alerts, isNot(contains('cerca')));
  });

  test('al terminar sale, olvida el viaje y limpia los avisos', () async {
    await start();
    expect(alerts.openScreens, ['v1']);
    await emit(_trip(SolicitudEstado.enRuta));
    expect(cache.remembered.toSet(), hasLength(1));
    expect(vm.shouldExit, isFalse);

    await emit(_trip(SolicitudEstado.completado));
    expect(vm.shouldExit, isTrue);
    expect(cache.forgotten, ['v1']);

    vm.dispose();
    expect(alerts.openScreens, isEmpty);
    expect(alerts.alerts, contains('limpiar'));
  });
}
