import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/route_info.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/client_trip/view_models/client_trip_view_model.dart';
import 'package:taxi_app/ui/client_trip/view_models/driver_movement.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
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
  late FakeLocationRepository location;
  var now = DateTime(2026, 1, 1, 12);

  Future<void> start() async {
    // Entre un punto y el siguiente siempre pasa algo de tiempo.
    var ticks = 0;
    vm = ClientTripViewModel(
      tripId: 'v1',
      trips: trips,
      routes: routes,
      cache: cache,
      alerts: alerts,
      externalApps: FakeExternalAppsRepository(),
      penalties: FakePenaltyRepository(),
      location: location,
      now: () => now,
      movement: DriverMovement(
        now: () => now.add(Duration(milliseconds: ++ticks)),
      ),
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
    now = DateTime(2026, 1, 1, 12);
    trips = FakeTripRepository();
    location = FakeLocationRepository();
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
      final alert = vm.progressAlert!;
      expect(alert.title, 'Llegas en ${vm.etaText} · ${vm.distanceText}');
      expect(alert.body, 'Cl. 7');
      expect(alerts.alerts.last, 'progreso:${alert.title}');
    },
  );

  group('en ruta', () {
    const halfway = Coordinates(4.63, -74.06);

    Future<void> ride() async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(_trip(SolicitudEstado.enCamino, driver: _pickup));
      await emit(_trip(SolicitudEstado.enRuta, driver: _pickup));
    }

    test('con la app abierta el vehículo sigue el GPS del cliente, y en '
        'segundo plano el del conductor', () async {
      await ride();
      expect(vm.progress, 0);
      location.moves.add(const Coordinates(4.612, -74.069));
      await pumpEventQueue();
      location.moves.add(halfway);
      await pumpEventQueue();
      expect(vm.driverPosition.value, halfway.latLng);
      expect(vm.progress, closeTo(0.5, 0.01));

      vm.onPaused();
      await pumpEventQueue();
      expect(location.moves.hasListener, isFalse);
      const next = Coordinates(4.64, -74.055);
      await emit(_trip(SolicitudEstado.enRuta, driver: next));
      expect(vm.driverPosition.value, next.latLng);
      expect(vm.progressAlert!.progress, closeTo(0.75, 0.01));

      vm.onResumed();
      expect(location.moves.hasListener, isTrue);
      await emit(_trip(SolicitudEstado.completado));
      expect(location.moves.hasListener, isFalse);
    });

    test('al validar el código la barra no se quita mientras se traza la '
        'ruta', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(_trip(SolicitudEstado.enCamino, driver: _pickup));
      final road = Completer<void>();
      routes.hold = road.future;
      await emit(_trip(SolicitudEstado.enRuta, driver: _pickup));
      trips.emitCode(const PickupCode(code: '4821', validated: true));
      await pumpEventQueue();
      expect(vm.progressAlert!.progress, 0);
      expect(vm.progressAlert!.title, startsWith('Llegas en '));
      road.complete();
      await pumpEventQueue();
      expect(alerts.alerts, isNot(contains('progreso:En camino a tu destino')));
    });

    test('pedido para otra persona: manda la posición del conductor', () async {
      await ride();
      // Quien lo pidió se quedó en casa.
      location.moves.add(_pickup);
      await emit(_trip(SolicitudEstado.enRuta, driver: halfway));
      expect(vm.driverPosition.value, halfway.latLng);
      location.moves.add(const Coordinates(4.6101, -74.07));
      await pumpEventQueue();
      expect(vm.driverPosition.value, halfway.latLng);
    });

    test('al volver a la app no salta al punto viejo del conductor', () async {
      await ride();
      location.moves.add(halfway);
      await pumpEventQueue();
      // Todavía a menos de 700 m de su último punto no iba; el siguiente lo
      // confirma.
      await emit(_trip(SolicitudEstado.enRuta, driver: halfway));
      location.moves.add(halfway);
      await pumpEventQueue();
      expect(vm.driverPosition.value, halfway.latLng);

      vm.onPaused();
      vm.onResumed();
      const ahead = Coordinates(4.64, -74.055);
      location.moves.add(ahead);
      await pumpEventQueue();
      expect(
        vm.driverPosition.value,
        ahead.latLng,
        reason: 'aparece donde va, aunque el conductor envió hace rato',
      );
      // Otro cambio del viaje con el punto de antes no lo devuelve.
      await emit(_trip(SolicitudEstado.enRuta, driver: halfway));
      expect(vm.driverPosition.value, ahead.latLng);
    });

    test('si el GPS del cliente se calla, vuelve a mandar el conductor y lo '
        'enciende otra vez', () async {
      await ride();
      const near = Coordinates(4.612, -74.069);
      location.moves.add(near);
      await pumpEventQueue();
      expect(vm.driverPosition.value, near.latLng);

      now = now.add(const Duration(seconds: 200));
      const next = Coordinates(4.614, -74.068);
      await emit(_trip(SolicitudEstado.enRuta, driver: next));
      expect(vm.driverPosition.value, next.latLng);
      expect(location.moves.hasListener, isTrue);
    });

    test('sin ruta al subir, la pide con el siguiente punto propio', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(_trip(SolicitudEstado.enCamino, driver: _pickup));
      routes.hasRoad = false;
      await emit(_trip(SolicitudEstado.enRuta, driver: _pickup));
      expect(vm.remainingRoute.value, isEmpty);

      routes.hasRoad = true;
      location.moves.add(_pickup);
      await pumpEventQueue();
      expect(vm.remainingRoute.value, isNotEmpty);
    });

    test('sin coordenadas del destino: el aviso va sin barra', () async {
      await start();
      addTearDown(() => vm.dispose());
      await emit(
        const Trip(
          id: 'v1',
          status: SolicitudEstado.enRuta,
          client: TripParty(id: 'u1', position: _pickup),
          driver: TripParty(id: 'c1', position: halfway),
          destinationAddress: 'Cl. 7',
        ),
      );
      final alert = vm.progressAlert!;
      expect((alert.title, alert.progress), ('En camino a tu destino', null));
    });
  });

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
