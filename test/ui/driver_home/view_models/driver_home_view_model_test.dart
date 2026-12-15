import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/app_user.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

void main() {
  late FakeUserRepository users;
  late FakeTripRequestRepository trips;
  late FakeDriverPresenceRepository presence;
  late FakeLocationRepository location;
  late FakeRouteRepository routes;
  late FakeTripAlertsRepository alerts;
  late FakeSessionRepository session;
  late DriverHomeViewModel vm;
  late List<DriverHomeEvent> events;

  const here = Coordinates(10, 10);

  DriverProfile profile({
    bool connected = true,
    bool member = true,
    DateTime? expires,
    String name = 'Ana Ruiz',
    String? vehicle = 'carro',
    int ratingCount = 3,
  }) => DriverProfile(
    id: 'c1',
    name: name,
    vehicleType: vehicle,
    isConnected: connected,
    membershipActive: member,
    membershipExpiresAt: expires,
    rating: 4.5,
    ratingCount: ratingCount,
  );

  OpenTripRequest request(
    String id, {
    double lat = 10.001,
    String? client,
    String? address = 'Calle 1',
    String? vehicle,
  }) => OpenTripRequest(
    id: id,
    clientId: client ?? 'cli-$id',
    pickup: Coordinates(lat, 10),
    destination: const Coordinates(10.1, 10.1),
    pickupAddress: address,
    vehicleType: vehicle,
    fare: 10000,
  );

  void build({bool welcome = false}) {
    vm = DriverHomeViewModel(
      auth: FakeAuthRepository(currentUserId: 'c1'),
      users: users,
      trips: trips,
      presence: presence,
      location: location,
      routes: routes,
      alerts: alerts,
      session: session,
      welcomeIfActive: welcome,
    );
    events = [];
    vm.events.listen(events.add);
    vm.start();
  }

  setUp(() {
    users = FakeUserRepository();
    trips = FakeTripRequestRepository();
    presence = FakeDriverPresenceRepository();
    location = FakeLocationRepository(gps: here);
    routes = FakeRouteRepository();
    alerts = FakeTripAlertsRepository();
    session = FakeSessionRepository();
    build();
  });

  Future<void> settle() => pumpEventQueue();

  Future<void> connected({DriverProfile? as}) async {
    users.emitDriver(as ?? profile());
    await settle();
  }

  group('perfil', () {
    test('el nombre guardado no pisa el del perfil', () async {
      session.emitName('Nombre viejo');
      await settle();
      expect(vm.displayName, 'Nombre viejo');
      await connected();
      expect(vm.displayName, 'Ana Ruiz');
      session.emitName('Otro viejo');
      await settle();
      expect(vm.displayName, 'Ana Ruiz');
    });

    test('sin calificación en el perfil usa la de sus viajes', () async {
      trips.tripRating = (average: 3.5, count: 2);
      await connected(as: profile(ratingCount: 0));
      expect(vm.rating, 3.5);
      expect(vm.ratingCount, 2);
      await connected();
      expect(vm.rating, 4.5);
    });
  });

  group('posición', () {
    test('desconectado NO publica su posición', () async {
      await connected(as: profile(connected: false));
      await vm.prepareLocation();
      await vm.refreshPosition();
      expect(vm.position, here);
      expect(presence.published, isEmpty);
    });

    test('sin red, preparar la ubicación termina igual', () async {
      presence.offline = true;
      await connected();
      await vm.prepareLocation().timeout(const Duration(seconds: 1));
      expect(vm.position, here);
    });

    test('al conectarse publica enseguida', () async {
      await connected(as: profile(connected: false));
      await vm.prepareLocation();
      await connected();
      expect(presence.published, [here]);
    });

    test('quieto solo da señal de vida; al moverse, republica', () async {
      await connected();
      expect(presence.published, [here]);
      location.gps = const Coordinates(10.0001, 10); // ~11 m
      await vm.refreshPosition();
      const far = Coordinates(10.01, 10);
      location.gps = far;
      await vm.refreshPosition();
      expect(presence.published, [here, null, far]);
    });

    test('late cada 2 min y para al desconectarse', () {
      fakeAsync((async) {
        build();
        users.emitDriver(profile());
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 4));
        expect(presence.published, hasLength(3));
        users.emitDriver(profile(connected: false));
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 10));
        expect(presence.published, hasLength(3));
      });
    });
  });

  group('conexión y membresía', () {
    test('alterna según el estado actual', () async {
      await connected(as: profile(connected: false));
      await vm.toggleConnection.execute();
      await connected();
      await vm.toggleConnection.execute();
      expect(users.driverCalls, ['conectar', 'desconectar']);
    });

    test('si falla, queda un error para mostrar', () async {
      await connected(as: profile(connected: false));
      users.driverWriteResult = Result.error(Exception('unavailable'));
      await vm.toggleConnection.execute();
      final result = vm.toggleConnection.result as Error<void>;
      expect('${result.error}', contains('Revisa tu conexión'));
      expect(vm.toggleConnection.running, isFalse);
    });

    test('activarla con la app abierta avisa y da la bienvenida', () async {
      await connected(as: profile(connected: false, member: false));
      expect(events, isEmpty);
      await connected(as: profile(connected: false));
      await connected(as: profile(connected: false));
      expect(events.single, isA<MembershipActivated>());
      expect(alerts.alerts, ['membresia']);
    });

    test('ya activa al abrir: bienvenida solo si viene del aviso', () async {
      await connected();
      expect(events, isEmpty);
      build(welcome: true);
      await connected();
      expect(events.single, isA<MembershipActivated>());
      expect(alerts.alerts, isEmpty);
    });

    test('vence sola a la hora exacta y lo desconecta', () {
      fakeAsync((async) {
        build();
        // `DateTime.now()` no avanza con fake_async: se espera el plazo real.
        users.emitDriver(
          profile(
            expires: DateTime.now().add(const Duration(milliseconds: 200)),
          ),
        );
        async.flushMicrotasks();
        expect(vm.hasMembership, isTrue);
        final end = DateTime.now().add(const Duration(milliseconds: 250));
        while (DateTime.now().isBefore(end)) {}
        async.elapse(const Duration(seconds: 1));
        expect(vm.hasMembership, isFalse);
        expect(
          users.driverCalls,
          containsAll(<String>['vencer', 'desconectar']),
        );
      });
    });

    test('volver a cliente guarda el rol; si falla no', () async {
      users.driverWriteResult = Result.error(Exception('sin red'));
      await vm.switchToClient.execute();
      expect(vm.switchToClient.error, isTrue);
      expect(session.cached.role, isNull);

      users.driverWriteResult = const Result.ok(null);
      await vm.switchToClient.execute();
      expect(session.cached.role, UserRole.client);
    });
  });

  group('solicitudes', () {
    test('solo conectado, cercanas, de su vehículo y ordenadas', () async {
      await connected(as: profile(connected: false));
      expect(trips.isOpenWatched, isFalse);
      await connected();
      trips.emitOpen([
        request('b', lat: 10.02),
        request('lejos', lat: 10.2),
        request('moto', vehicle: 'moto'),
        request('a'),
      ]);
      await settle();
      expect(vm.requests.map((r) => r.id), ['a', 'b']);

      await connected(as: profile(vehicle: 'moto'));
      expect(vm.requests.map((r) => r.id), ['moto', 'a', 'b']);

      await connected(as: profile(connected: false));
      expect(vm.requests, isEmpty);
      expect(trips.isOpenWatched, isFalse);
    });

    test('marca como nueva la última en llegar, hasta abrirla', () async {
      List<String> news() => [
        for (final r in vm.requests)
          if (vm.isNew(r)) r.id,
      ];
      await connected();
      // Las que ya estaban al conectarse no son novedad.
      trips.emitOpen([request('a')]);
      await settle();
      expect(news(), isEmpty);

      trips.emitOpen([request('a'), request('b')]);
      await settle();
      expect(news(), ['b']);

      trips.emitOpen([request('a'), request('b'), request('c')]);
      await settle();
      expect(news(), ['c']);

      vm.openRequest(vm.requests.firstWhere((r) => r.id == 'c'));
      expect(news(), isEmpty);
    });

    test('completa la dirección que falta', () async {
      location.address = 'Parque Central';
      await connected();
      trips.emitOpen([request('a', address: null)]);
      await settle();
      expect(vm.requests.single.pickupAddress, 'Parque Central');
    });

    test('retira el aviso solo si al cliente no le queda otra', () async {
      await connected();
      trips.emitOpen([
        request('1', client: 'A'),
        request('2', client: 'A'),
        request('3', client: 'B'),
      ]);
      await settle();
      expect(alerts.staleChecks, [
        {'A', 'B'},
      ]);
      trips.emitOpen([request('2', client: 'A')]);
      await settle();
      expect(alerts.dismissed, {'B'});
      expect(alerts.staleChecks, hasLength(1));
    });
  });

  group('solicitud abierta', () {
    setUp(() async {
      await connected();
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      await settle();
    });

    test('suma una vista y traza los dos tramos', () async {
      expect(trips.calls, ['visto:a']);
      expect(vm.pickupRoute, [here, const Coordinates(10.001, 10)]);
      expect(vm.tripRoute.last, const Coordinates(10.1, 10.1));
      vm.closeRequest();
      vm.openRequest(vm.requests.single);
      await settle();
      expect(trips.calls, ['visto:a']);
    });

    test('sin ruta por calle no dibuja nada', () async {
      routes.hasRoad = false;
      vm.openRequest(vm.requests.single);
      await settle();
      expect(vm.pickupRoute, isEmpty);
    });

    test('refleja el cambio de oferta del cliente', () async {
      trips.emitOpen([
        OpenTripRequest(
          id: 'a',
          clientId: 'cli-a',
          pickup: const Coordinates(10.001, 10),
          fare: 14000,
        ),
      ]);
      await settle();
      expect(vm.selected!.fare, 14000);
    });

    test('distingue si la canceló el cliente o no se sabe', () async {
      trips.emitAvailability(RequestAvailability.open);
      await settle();
      expect(vm.selected, isNotNull);

      trips.emitAvailability(RequestAvailability.cancelledByClient);
      await settle();
      expect(vm.selected, isNull);
      expect((events.single as RequestClosed).cancelledByClient, isTrue);
      expect(trips.isAvailabilityWatched, isFalse);

      vm.openRequest(vm.requests.single);
      trips.emitAvailability(RequestAvailability.unavailable);
      await settle();
      expect((events.last as RequestClosed).cancelledByClient, isFalse);
    });

    test('aceptar usa posición fresca y navega una sola vez', () async {
      const now = Coordinates(10.002, 10);
      location.gps = now;
      await vm.accept.execute();
      trips.emitAvailability(RequestAvailability.assignedToMe);
      trips.emitAssigned('a');
      trips.emitAssigned('a');
      await settle();
      expect(trips.calls, contains('conductorAcepta:a'));
      expect(trips.lastDriverPosition, now);
      expect(trips.lastDriver!.name, 'Ana Ruiz');
      expect(events.whereType<TripAssigned>().map((e) => e.requestId), ['a']);
    });

    test('tras tomar el viaje no vuelve a figurar disponible', () async {
      await vm.accept.execute();
      presence.published.clear();
      await vm.refreshPosition();
      expect(presence.published, isEmpty);
    });

    test('si no puede aceptar, la tarjeta sigue y no navega', () async {
      trips.writeResult = const Result.error(MembershipInactiveException());
      await vm.accept.execute();
      await settle();
      expect(
        (vm.accept.result as Error).error,
        isA<MembershipInactiveException>(),
      );
      expect(vm.selected, isNotNull);
      expect(events, isEmpty);
    });

    test('un error técnico no llega crudo a la pantalla', () async {
      trips.writeResult = Result.error(Exception('[cloud_firestore/x]'));
      await vm.accept.execute();
      expect('${(vm.accept.result as Error).error}', contains('tu conexión'));
      await vm.sendCounteroffer.execute(12000);
      expect(
        '${(vm.sendCounteroffer.result as Error).error}',
        contains('tu conexión'),
      );
    });

    test('la contraoferta se ve enseguida', () async {
      await vm.sendCounteroffer.execute(12000);
      expect(trips.calls, contains('contraoferta:a:12000'));
      expect(vm.selected!.myOffer, 12000);
    });

    test('desconectarse la cierra', () async {
      await connected(as: profile(connected: false));
      expect(vm.selected, isNull);
      expect(trips.isAvailabilityWatched, isFalse);
    });
  });

  test('viaje asignado sin tener la tarjeta abierta', () async {
    trips.emitAssigned(null);
    trips.emitAssigned('x');
    await settle();
    expect((events.single as TripAssigned).requestId, 'x');
  });

  test('sugerencias de contraoferta', () {
    expect(DriverHomeViewModel.counterofferOptions(8000), [
      9000,
      10000,
      11000,
      13000,
      15000,
    ]);
    expect(DriverHomeViewModel.counterofferOptions(null).first, 11000);
  });

  test('cerrar la pantalla con todo en curso no revienta', () async {
    await connected();
    trips.emitOpen([request('a')]);
    await settle();
    vm.openRequest(vm.requests.single);
    final accepting = vm.accept.execute();
    vm.dispose();
    await accepting;
    trips.emitAssigned('a');
    await settle();
  });
}
