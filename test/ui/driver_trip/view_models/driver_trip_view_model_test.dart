import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/domain/models/trip.dart';
import 'package:taxi_app/ui/core/trip_metrics.dart';
import 'package:taxi_app/ui/driver_trip/view_models/driver_trip_view_model.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_driver_pause_repository.dart';
import '../../../../testing/fakes/fake_driver_tracking_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_cache_repository.dart';
import '../../../../testing/fakes/fake_trip_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

const _pickup = Coordinates(4.61, -74.07);
const _destination = Coordinates(4.65, -74.05);

Trip _trip(
  String status, {
  DateTime? waitingSince,
  String payment = '',
  Coordinates? destination = _destination,
  Coordinates driver = const Coordinates(4.60, -74.08),
}) => Trip(
  id: 'v1',
  status: status,
  client: const TripParty(id: 'u1', name: 'Ana', position: _pickup),
  driver: TripParty(id: 'c1', name: 'Juan', position: driver),
  destinationAddress: 'Destino',
  destination: destination,
  waitingSince: waitingSince,
  paymentMethod: payment,
);

void main() {
  setUpAll(setupFirebaseForTests);

  late FakeTripRepository trips;
  late FakeUserRepository users;
  late FakeDriverTrackingRepository tracking;
  late FakeTripCacheRepository cache;
  late FakeTripAlertsRepository alerts;
  late DriverTripViewModel vm;
  late FakeRouteRepository routes;
  late FakeExternalAppsRepository apps;
  late DateTime now;
  late bool disposed;

  setUp(() async {
    trips = FakeTripRepository();
    users = FakeUserRepository();
    tracking = FakeDriverTrackingRepository();
    cache = FakeTripCacheRepository();
    alerts = FakeTripAlertsRepository();
    routes = FakeRouteRepository();
    apps = FakeExternalAppsRepository();
    now = DateTime(2026, 1, 1, 12, 0, 30);
    disposed = false;
    vm = DriverTripViewModel(
      tripId: 'v1',
      driverId: 'c1',
      trips: trips,
      routes: routes,
      users: users,
      tracking: tracking,
      cache: cache,
      alerts: alerts,
      externalApps: apps,
      pauses: FakeDriverPauseRepository(),
      penalties: FakePenaltyRepository(),
      now: () => now,
      chat: TripChatViewModel(
        tripId: 'v1',
        currentUserId: 'c1',
        otherPartyLabel: 'cliente',
        chats: FakeTripChatRepository(),
        alerts: alerts,
      ),
    );
    await vm.init();
  });
  tearDown(() {
    if (!disposed) vm.dispose();
  });

  Future<void> emit(Trip trip) async {
    trips.emit(trip);
    await pumpEventQueue();
  }

  group('GPS', () {
    test('envía desde que abre hasta que cierra, también en segundo plano', () {
      expect(tracking.active, isTrue);
      vm.onPaused();
      expect(tracking.active, isTrue);
      vm.dispose();
      disposed = true;
      expect(tracking.active, isFalse);
      expect(alerts.openScreens, isEmpty);
    });

    test('hacia el destino sigue en segundo plano, sin reiniciar el GPS y a '
        'otro ritmo', () async {
      await emit(_trip(SolicitudEstado.enCamino));
      expect(tracking.onBoard, isFalse);

      vm.onPaused();
      await emit(_trip(SolicitudEstado.enRuta));
      expect(tracking.active, isTrue);
      expect(tracking.stops, 0);
      expect(tracking.onBoard, isTrue);
    });

    test('si el sistema lo apagó, al volver se enciende', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      tracking.active = false;
      await vm.onResumed();
      expect(tracking.active, isTrue);
      expect(tracking.currentSent, 0, reason: 'encenderlo ya envía uno');
    });

    test('si seguía encendido, abrir la app envía un punto', () async {
      await emit(_trip(SolicitudEstado.asignado));
      await vm.onResumed();
      expect(tracking.currentSent, 1);
    });

    test('su mapa sigue al teléfono, no a lo guardado en el viaje', () async {
      await emit(_trip(SolicitudEstado.asignado));
      expect(vm.canReportArrival, isFalse);
      tracking.gps.add(_pickup);
      await pumpEventQueue();
      expect(vm.driverPosition, _pickup.latLng);
      expect(vm.canReportArrival, isTrue);

      // Un cambio del viaje trae la posición vieja: no lo devuelve.
      await emit(_trip(SolicitudEstado.asignado));
      expect(vm.driverPosition, _pickup.latLng);
    });

    test('al llegar envía su posición', () async {
      await vm.reportArrival.execute();
      expect(tracking.currentSent, 1);
    });

    test('al terminar el viaje deja de enviar y no vuelve al abrir', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      await emit(_trip(SolicitudEstado.completado));
      await pumpEventQueue();
      expect(tracking.active, isFalse);

      await vm.onResumed();
      expect(tracking.active, isFalse);
      expect(tracking.currentSent, 0);
    });

    test('al cancelar el conductor deja de enviar enseguida', () async {
      await emit(_trip(SolicitudEstado.asignado));
      await vm.cancel.execute('Otro motivo');
      expect(tracking.active, isFalse);
    });
  });

  group('llegada', () {
    test('si falla, avisa una vez y se puede reintentar', () async {
      trips.fail = true;
      await vm.reportArrival.execute();
      expect(vm.arrivalReported, isFalse);
      expect(vm.takeError(), contains('No se pudo reportar la llegada'));
      expect(vm.takeError(), isNull);

      trips.fail = false;
      await vm.reportArrival.execute();
      await vm.reportArrival.execute();
      expect(vm.arrivalReported, isTrue);
      expect(trips.statuses, [SolicitudEstado.enEspera]);
    });

    test('doble toque: se escribe una vez', () async {
      await Future.wait([
        vm.reportArrival.execute(),
        vm.reportArrival.execute(),
      ]);
      expect(trips.statuses, [SolicitudEstado.enEspera]);
    });
  });

  group('espera y código', () {
    test('cuenta desde la hora del servidor y se corrige sola', () async {
      final since = DateTime(2026, 1, 1, 12);
      await emit(_trip(SolicitudEstado.asignado));
      await emit(_trip(SolicitudEstado.enEspera, waitingSince: since));
      expect(vm.wait.visible, isTrue);
      expect(vm.wait.secondsLeft, 150);

      now = DateTime(2026, 1, 1, 12, 1);
      await emit(_trip(SolicitudEstado.enEspera, waitingSince: since));
      expect(vm.wait.secondsLeft, 120);
    });

    test('con el código abierto la espera no vuelve a taparlo', () async {
      await emit(_trip(SolicitudEstado.asignado));
      vm.wait.openCode();
      await emit(_trip(SolicitudEstado.enEspera));
      expect(vm.wait.visible, isFalse);
      await emit(_trip(SolicitudEstado.enCamino));
      expect(vm.wait.visible, isFalse);
    });

    test('cerrar el código sin validar devuelve la espera, ya lista', () async {
      await emit(_trip(SolicitudEstado.enCamino));
      expect(vm.wait.clientReady, isTrue);
      vm.wait.openCode();
      expect(vm.wait.visible, isFalse);
      vm.codeClosed(validated: false);
      expect(vm.wait.visible, isTrue);
      expect(vm.wait.clientReady, isTrue);
    });

    test('cerrar el código no regala tiempo', () async {
      await emit(_trip(SolicitudEstado.enEspera));
      vm.wait.secondsLeft = 42;
      vm.wait.openCode();
      vm.codeClosed(validated: false);
      expect(vm.wait.secondsLeft, 42);
    });

    test('validado, o con el viaje cerrado, la espera no vuelve', () async {
      await emit(_trip(SolicitudEstado.enCamino));
      vm.wait.openCode();
      vm.codeClosed(validated: true);
      expect(vm.wait.visible, isFalse);

      vm.wait.openCode();
      await emit(_trip(SolicitudEstado.cancelado));
      vm.codeClosed(validated: false);
      expect(vm.wait.visible, isFalse);
    });

    test('dos validaciones a la vez: solo una escribe', () async {
      await emit(_trip(SolicitudEstado.enCamino));
      trips.code = '1234';
      final first = vm.validateCode('1234');
      final second = vm.validateCode('1234');
      expect(
        (await second as Ok<PickupCodeResult>).value,
        PickupCodeResult.inProgress,
      );
      expect(
        (await first as Ok<PickupCodeResult>).value,
        PickupCodeResult.correct,
      );
      expect(trips.statuses, [SolicitudEstado.enRuta]);
      expect(vm.wait.visible, isFalse);
    });
  });

  group('tramos', () {
    test('al recoger al cliente cambia de objetivo y de ruta', () async {
      await emit(_trip(SolicitudEstado.asignado));
      expect(vm.target, _pickup.latLng);
      expect(vm.leg.route.last, _pickup.latLng);
      expect(vm.etaText, isNot('--'));
      expect(vm.distanceText, isNot('--'));

      await emit(_trip(SolicitudEstado.enRuta));
      expect(vm.target, _destination.latLng);
      expect(vm.leg.route.last, _destination.latLng);
      expect(vm.isAtDestination, isFalse, reason: 'recién arranca');
    });

    test('junto al destino se puede terminar, una sola vez', () async {
      await emit(_trip(SolicitudEstado.enRuta, driver: _destination));
      expect(vm.isAtDestination, isTrue);
      await Future.wait([vm.finish.execute(null), vm.finish.execute(null)]);
      expect(trips.statuses, [SolicitudEstado.completado]);
      expect(trips.finishedElsewhere, (reason: null, meters: null));
    });

    test('al volver de otra app se lee el GPS antes de decidir', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      expect(vm.isAtDestination, isFalse);
      tracking.onSendCurrent = () =>
          trips.emit(_trip(SolicitudEstado.enRuta, driver: _destination));
      final refreshed = vm.refreshPosition();
      expect(vm.busy, isTrue);
      await refreshed;
      await pumpEventQueue();
      expect(vm.busy, isFalse);
      expect(vm.isAtDestination, isTrue);
    });

    test('lejos del destino termina con el motivo y la distancia', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      final meters = vm.metersToTarget;
      expect(meters, greaterThan(150));
      await vm.finish.execute((reason: 'Vía cerrada', meters: meters));
      expect(trips.finishedElsewhere, (reason: 'Vía cerrada', meters: meters));
    });

    test('avanzar por la ruta no pide otra; desviarse sí, con pausa', () async {
      // Primero al este y luego al norte (así la arma el repositorio falso).
      Trip at(double lat, double lng) =>
          _trip(SolicitudEstado.asignado, driver: Coordinates(lat, lng));
      await emit(at(4.60, -74.08));
      expect(routes.roadTraces, 1);
      final whole = vm.leg.distanceMeters!;
      for (final lng in [-74.078, -74.075, -74.071]) {
        await emit(at(4.60, lng));
      }
      expect(routes.roadTraces, 1);
      expect(vm.leg.distanceMeters, lessThan(whole));

      await emit(at(4.598, -74.071));
      expect(routes.roadTraces, 1, reason: 'aún en la pausa');
      now = now.add(const Duration(seconds: 9));
      await emit(at(4.598, -74.0705));
      expect(routes.roadTraces, 2);
    });

    test(
      'sin ubicación del destino: mapa, terminar y aviso al navegar',
      () async {
        await emit(_trip(SolicitudEstado.enRuta, destination: null));
        expect(vm.mapTarget, _pickup.latLng);
        expect(vm.isAtDestination, isTrue);
        await vm.openNavigation();
        expect(apps.navigations, isEmpty);
        expect(vm.takeError(), contains('Guíate por la dirección'));
      },
    );

    test('si no abre la navegación, lo dice', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      apps.succeed = false;
      await vm.openNavigation();
      expect(vm.takeError(), contains('No se pudo abrir el mapa'));
    });

    test('si no se pudo terminar, lo dice', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      trips.fail = true;
      await vm.finish.execute(null);
      expect(vm.takeError(), contains('No se pudo terminar el viaje'));
      expect(vm.busy, isFalse);
    });
  });

  test('si el cliente subió mientras confirmaba, no cancela', () async {
    await emit(_trip(SolicitudEstado.enCamino));
    final wasOnBoard = vm.onBoard;
    expect(vm.canStillCancel(wasOnBoard: wasOnBoard), isTrue);
    await emit(_trip(SolicitudEstado.enRuta));
    expect(vm.canStillCancel(wasOnBoard: wasOnBoard), isFalse);
    await emit(_trip(SolicitudEstado.completado));
    expect(vm.canStillCancel(wasOnBoard: true), isFalse);
  });

  test('cambio de pago: avisa solo si cambió de verdad', () async {
    await emit(_trip(SolicitudEstado.asignado, payment: 'Efectivo'));
    await emit(_trip(SolicitudEstado.asignado, payment: 'EFECTIVO'));
    expect(vm.takePaymentChange(), isNull);
    await emit(_trip(SolicitudEstado.asignado, payment: 'Nequi'));
    expect(vm.takePaymentChange(), 'Nequi');
    expect(vm.takePaymentChange(), isNull);
    expect(alerts.alerts, contains('pago:Nequi'));
  });

  test('perfil corregido a mitad del viaje: se copia a la solicitud', () async {
    users.emitDriver(const DriverProfile(id: 'c1', name: 'Juan'));
    await pumpEventQueue();
    expect(trips.driverChanges, isEmpty);
    users.emitDriver(const DriverProfile(id: 'c1', name: 'Juan Pérez'));
    await pumpEventQueue();
    expect(trips.driverChanges, [('Juan', 'Juan Pérez')]);
  });

  group('salida', () {
    test('la canceló el cliente: avisa, sale y olvida el viaje', () async {
      await emit(_trip(SolicitudEstado.asignado));
      expect(cache.remembered.toSet(), hasLength(1));
      await emit(_trip(SolicitudEstado.cancelado));
      expect(vm.shouldExit, isTrue);
      expect(vm.exitMessage, contains('El cliente canceló'));
      expect(alerts.alerts, contains('cancelado por cliente'));
      expect(cache.forgotten, ['v1']);
    });

    test('cancelada en ruta: el aviso no se borra solo', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      await emit(_trip(SolicitudEstado.cancelado));
      expect(alerts.alerts, contains('cancelado por cliente en ruta'));
    });

    test('sin respuesta: la notificación, solo en segundo plano', () async {
      await emit(_trip(SolicitudEstado.enEspera));
      vm.onPaused();
      await emit(_trip(SolicitudEstado.sinRespuesta));
      expect(vm.exitMessage, contains('no respondió a tiempo'));
      expect(alerts.alerts, contains('sin respuesta'));
    });

    test('la borraron con el viaje abierto', () async {
      await emit(_trip(SolicitudEstado.asignado));
      await emit(_trip(''));
      expect(vm.shouldExit, isTrue);
      expect(vm.exitMessage, isNotNull);
      expect(cache.forgotten, ['v1']);
    });

    test('la borraron y las reglas cortan la lectura', () async {
      trips.emitError(const TripUnavailableException());
      await pumpEventQueue();
      expect(vm.shouldExit, isTrue);
      expect(vm.takeError(), isNull);
    });

    test('un primer dato vacío o un corte de red no sacan del viaje', () async {
      await emit(_trip(''));
      trips.emitError(Exception('unavailable'));
      await pumpEventQueue();
      expect(vm.shouldExit, isFalse);
      expect(vm.takeError(), isNot(contains('unavailable')));
    });
  });

  group('cancelar', () {
    test('con motivo, una vez, y sale con su propio mensaje', () async {
      await emit(_trip(SolicitudEstado.enRuta));
      await Future.wait([
        vm.cancel.execute('El cliente no aparece'),
        vm.cancel.execute('El cliente no aparece'),
      ]);
      expect(trips.cancellations, [
        (by: 'conductor', reason: 'El cliente no aparece'),
      ]);
      await emit(_trip(SolicitudEstado.cancelado));
      expect(vm.exitMessage, contains('Cancelaste el viaje'));
      expect(alerts.alerts, isNot(contains('cancelado por cliente')));
    });

    test('la penalización: solo a bordo y sin motivo exento', () async {
      await emit(_trip(SolicitudEstado.asignado));
      await vm.cancel.execute('Otro motivo');
      expect(trips.penaltyNotified, isFalse);
      await emit(_trip(SolicitudEstado.enRuta));
      await vm.cancel.execute('No me siento seguro');
      expect(trips.penaltyNotified, isFalse);
      await vm.cancel.execute('Otro motivo');
      expect(trips.penaltyNotified, isTrue);
    });

    test('si falla, lo dice y el GPS sigue', () async {
      await emit(_trip(SolicitudEstado.asignado));
      trips.fail = true;
      await vm.cancel.execute('Otro motivo');
      expect(vm.takeError(), contains('No se pudo cancelar el viaje'));
      expect(vm.canCancel, isTrue);
      expect(tracking.active, isTrue);
    });

    test('un viaje terminado no se cancela', () async {
      await emit(_trip(SolicitudEstado.completado));
      expect(vm.canCancel, isFalse);
      await vm.cancel.execute('Otro motivo');
      expect(trips.cancellations, isEmpty);
    });
  });
}
