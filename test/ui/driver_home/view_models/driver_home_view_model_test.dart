import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/driver_profile.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/domain/models/driver_status.dart';
import 'package:taxi_app/domain/models/vehicle_card.dart';
import 'package:taxi_app/domain/models/wallet_movement.dart';
import 'package:taxi_app/domain/models/open_trip_request.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_presence_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_wallet_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_route_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_alerts_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';
import '../../../../testing/fakes/fake_penalty_repository.dart';
import '../../../test_helpers/firebase_test_setup.dart';

void main() {
  late FakeUserRepository users;
  late FakeTripRequestRepository trips;
  late FakeDriverPresenceRepository presence;
  late FakeLocationRepository location;
  late FakeRouteRepository routes;
  late FakeTripAlertsRepository alerts;
  late FakeSessionRepository session;
  late FakeSupportChatRepository support;
  late FakeDriverStatusRepository status;
  late FakeWalletRepository wallet;
  late DriverHomeViewModel vm;
  late List<DriverHomeEvent> events;

  const here = Coordinates(10, 10);
  const verifiedStatus = DriverStatus(
    identity: IdentityState.verified,
    isActivated: true,
  );

  DriverProfile profile({
    bool connected = true,
    String name = 'Ana Ruiz',
    String? vehicle = 'carro',
    int ratingCount = 3,
  }) => DriverProfile(
    id: 'c1',
    name: name,
    vehicleType: vehicle,
    isConnected: connected,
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

  void build() {
    vm = DriverHomeViewModel(
      penalties: FakePenaltyRepository(),
      finishedTrips: FakeTripRepository(),
      support: support,
      auth: FakeAuthRepository(currentUserId: 'c1'),
      users: users,
      trips: trips,
      presence: presence,
      location: location,
      routes: routes,
      alerts: alerts,
      session: session,
      status: status,
      wallet: wallet,
    );
    events = [];
    vm.events.listen(events.add);
    vm.start();
  }

  /// Otro view model con lo que la prueba preparó; el del `setUp` se cierra
  /// para que no publique también.
  void rebuild() {
    vm.dispose();
    build();
  }

  // El error del perfil se reporta a Crashlytics.
  setUpAll(setupFirebaseForTests);

  setUp(() {
    users = FakeUserRepository();
    trips = FakeTripRequestRepository();
    presence = FakeDriverPresenceRepository();
    location = FakeLocationRepository(gps: here);
    routes = FakeRouteRepository();
    alerts = FakeTripAlertsRepository();
    session = FakeSessionRepository();
    support = FakeSupportChatRepository();
    status = FakeDriverStatusRepository(status: verifiedStatus);
    wallet = FakeWalletRepository();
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

    test(
      'el globo de medios de pago sale una vez y se va al registrarlos',
      () async {
        await connected();
        await vm.maybeShowPaymentsHint();
        expect(vm.showPaymentsHint, isTrue);
        users.emitDriver(
          const DriverProfile(id: 'c1', hasPaymentAccounts: true),
        );
        await settle();
        expect(vm.showPaymentsHint, isFalse);
        // Ya salió en este teléfono: no vuelve.
        await connected();
        await vm.maybeShowPaymentsHint();
        expect(vm.showPaymentsHint, isFalse);
      },
    );

    test('con medios de pago registrados no sale', () async {
      await connected(
        as: const DriverProfile(id: 'c1', hasPaymentAccounts: true),
      );
      await vm.maybeShowPaymentsHint();
      expect(vm.showPaymentsHint, isFalse);
      expect(session.paymentsHinted, isEmpty);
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

  group('entrada', () {
    test('conectado: espera perfil, posición y solicitudes', () async {
      await vm.prepareLocation();
      expect(vm.isReady, isFalse);
      await connected();
      expect(vm.isReady, isFalse);
      trips.emitOpen([request('a')]);
      await settle();
      expect(vm.isReady, isTrue);
      expect(vm.requests, hasLength(1));
    });

    test('desconectado o sin GPS no espera solicitudes ni posición', () async {
      await connected(as: profile(connected: false));
      expect(vm.isReady, isFalse);
      vm.skipLocation();
      expect(vm.isReady, isTrue);
    });

    test('si el perfil no llega por un error, ofrece reintentar', () async {
      users.failDriver(Exception('permission-denied'));
      await settle();
      expect(vm.profileFailed, isTrue);
      vm.retryProfile();
      expect(vm.profileFailed, isFalse);
      await connected(as: profile(connected: false));
      expect(vm.isProfileLoaded, isTrue);
    });

    test('con GPS o red lentos se muestra a los 6 s, nunca sin perfil', () {
      fakeAsync((async) {
        build();
        async.elapse(DriverHomeViewModel.entryTimeout);
        expect(vm.isReady, isFalse);
        users.emitDriver(profile());
        async.flushMicrotasks();
        expect(vm.isReady, isTrue);
        vm.dispose();
      });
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

  group('a la vista del cliente', () {
    // ~33 m al norte por paso.
    Coordinates step(int n) => Coordinates(10 + n * 0.0003, 10);

    void run(void Function(FakeAsync async) body) => fakeAsync((async) {
      build();
      users.emitDriver(profile());
      async.flushMicrotasks();
      presence.published.clear();
      body(async);
      vm.dispose();
    });

    void drive(FakeAsync async, int steps) {
      for (var n = 1; n <= steps; n++) {
        location.gps = step(n);
        async.elapse(DriverHomeViewModel.liveInterval);
      }
    }

    test('con una solicitud cerca envía cada 10 s mientras se mueve', () {
      run((async) {
        trips.emitOpen([request('a')]);
        async.flushMicrotasks();
        drive(async, 3);
        expect(presence.published, [step(1), step(2), step(3)]);
        // Detenido no escribe de más.
        async.elapse(const Duration(seconds: 60));
        expect(presence.published, hasLength(3));
      });
    });

    test('también si es de otro vehículo o está a 4 km: el cliente lo ve', () {
      run((async) {
        // ~3,6 km: no entra en su lista, pero el cliente lo tiene en el mapa.
        trips.emitOpen([request('a', lat: 10.032, vehicle: 'moto')]);
        async.flushMicrotasks();
        expect(vm.requests, isEmpty);
        drive(async, 1);
        expect(presence.published, [step(1)]);
      });
    });

    test('sin nadie buscando cerca no envía seguido', () {
      run((async) {
        trips.emitOpen([request('lejos', lat: 10.1)]);
        async.flushMicrotasks();
        drive(async, 6);
        expect(presence.published, isEmpty);
      });
    });

    test('deja de enviar al irse la solicitud, minimizar o desconectarse', () {
      for (final stop in <void Function()>[
        () => trips.emitOpen([]),
        () => vm.enterBackground(),
        () => users.emitDriver(profile(connected: false)),
      ]) {
        run((async) {
          trips.emitOpen([request('a')]);
          async.flushMicrotasks();
          drive(async, 1);
          stop();
          async.flushMicrotasks();
          presence.published.clear();
          location.gps = step(3);
          async.elapse(const Duration(seconds: 60));
          expect(presence.published, isEmpty);
        });
      }
    });

    test('sale del mapa al desconectarse y al tomar un viaje', () async {
      await connected();
      expect(presence.removals, 0);
      await connected(as: profile(connected: false));
      expect(presence.removals, 1);

      await connected();
      trips.emitAssigned('v1');
      await settle();
      expect(presence.removals, 2);
      presence.published.clear();
      await vm.refreshPosition();
      expect(presence.published, isEmpty);
    });
  });

  group('segundo plano', () {
    test('abre y se sale de una: queda la posición que ya se conocía', () {
      fakeAsync((async) {
        const recent = Coordinates(10.0002, 10);
        location.recent = recent;
        build();
        unawaited(vm.prepareLocation());
        vm.enterBackground();
        users.emitDriver(profile());
        async.flushMicrotasks();
        async.elapse(const Duration(minutes: 10));
        // Una sola vez, y nada más después.
        expect(presence.published, hasLength(1));
        vm.dispose();
      });
    });

    test('minimizada ni lee el GPS ni publica; al volver, sí', () {
      fakeAsync((async) {
        build();
        users.emitDriver(profile());
        async.flushMicrotasks();
        expect(presence.published, [here]);

        vm.enterBackground();
        const far = Coordinates(10.01, 10);
        location.gps = far;
        async.elapse(const Duration(minutes: 30));
        // Ni aunque el perfil cambie con la app minimizada.
        users.emitDriver(profile(connected: false));
        users.emitDriver(profile());
        async.flushMicrotasks();
        expect(presence.published, [here]);
        expect(vm.position, here);

        vm.enterForeground();
        unawaited(vm.refreshPosition());
        async.flushMicrotasks();
        expect(presence.published, [here, far]);
        expect(vm.position, far);
        vm.dispose();
      });
    });

    test('se minimiza mientras el GPS responde: no publica', () async {
      await connected();
      presence.published.clear();
      final reading = vm.refreshPosition();
      vm.enterBackground();
      await reading;
      expect(presence.published, isEmpty);
    });

    test('minimizada sigue recibiendo solicitudes', () async {
      await connected();
      vm.enterBackground();
      trips.emitOpen([request('a')]);
      await settle();
      expect(vm.requests, hasLength(1));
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

    test('la membresía ya no cuenta: ni se escribe ni avisa', () async {
      await connected(as: profile(connected: false));
      await connected();
      expect(events, isEmpty);
      expect(alerts.alerts, isEmpty);
      expect(users.driverCalls, isEmpty);
    });
  });

  group('actualización obligatoria (001 RF-74)', () {
    test(
      'se desconecta: ni publica, ni recibe, ni vuelve a conectarse',
      () async {
        await connected();
        trips.emitOpen([request('a')]);
        await settle();
        expect(vm.requests, isNotEmpty);

        vm.suspendForUpdate();
        await settle();
        expect(presence.removals, 1);
        expect(trips.isOpenWatched, isFalse);
        expect(vm.requests, isEmpty);
        expect(users.driverCalls, ['desconectar']);

        // Aunque el perfil llegue otra vez "Conectado", sigue fuera.
        presence.published.clear();
        await connected();
        await vm.refreshPosition();
        expect(presence.published, isEmpty);
        expect(trips.isOpenWatched, isFalse);

        vm.suspendForUpdate();
        await settle();
        expect(users.driverCalls, ['desconectar'], reason: 'una sola vez');
      },
    );

    test('desconectado no escribe nada', () async {
      await connected(as: profile(connected: false));
      vm.suspendForUpdate();
      await settle();
      expect(users.driverCalls, isEmpty);
      await connected();
      expect(presence.published, isEmpty);
    });
  });

  group('fase previa (002 RF-46)', () {
    test('sin validar: publica, recibe y ve la alerta', () async {
      status.status = DriverStatus.empty;
      rebuild();
      await connected();
      expect(vm.commissionMode, isFalse);
      expect(presence.published, [here]);
      expect(trips.isOpenWatched, isTrue);
      expect(vm.identityAlert, IdentityState.unverified);
    });

    for (final state in [
      IdentityState.inReview,
      IdentityState.rejected,
      IdentityState.blocked,
    ]) {
      test('${state.name}: recibe igual y ve la alerta', () async {
        status.status = DriverStatus(identity: state);
        rebuild();
        await connected();
        expect(presence.published, [here]);
        expect(vm.identityAlert, state);
      });
    }

    test('validado: sin alerta', () async {
      await connected();
      expect(vm.identityAlert, isNull);
    });

    test('deshabilitado o en pausa no publica ni recibe', () async {
      status.status = const DriverStatus(
        identity: IdentityState.verified,
        isActivated: true,
        disabled: true,
      );
      rebuild();
      await connected();
      expect(presence.published, isEmpty);
      expect(trips.isOpenWatched, isFalse);

      status.emit(
        DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          pausedUntil: DateTime.now().add(const Duration(hours: 1)),
        ),
      );
      await settle();
      expect(presence.published, isEmpty);

      status.emit(verifiedStatus);
      await settle();
      expect(presence.published, [here]);
      expect(trips.isOpenWatched, isTrue);
    });

    test('sin el programa todavía no publica', () async {
      final program = StreamController<CommissionProgram>();
      addTearDown(program.close);
      status = _SlowProgram(program.stream, verifiedStatus);
      rebuild();
      await connected();
      expect(presence.published, isEmpty);
      program.add(CommissionProgram.none);
      await settle();
      expect(presence.published, [here]);
    });

    test('un tester pasa al modo comisión en su fecha, sin reiniciar', () {
      fakeAsync((async) {
        status.status = DriverStatus(
          identity: IdentityState.unverified,
          testerSince: DateTime.now().add(const Duration(milliseconds: 200)),
        );
        rebuild();
        users.emitDriver(profile());
        async.flushMicrotasks();
        expect(vm.commissionMode, isFalse);
        expect(presence.published, [here]);
        // `DateTime.now()` no avanza con fake_async: se espera el plazo real.
        final end = DateTime.now().add(const Duration(milliseconds: 250));
        while (DateTime.now().isBefore(end)) {}
        async.elapse(const Duration(seconds: 1));
        expect(vm.commissionMode, isTrue);
        // Sin validar ya no recibe: sale del mapa.
        expect(trips.isOpenWatched, isFalse);
        expect(presence.removals, greaterThanOrEqualTo(1));
        vm.dispose();
      });
    });

    for (final (phase, program) in [
      ('previa', CommissionProgram.none),
      ('comisión', CommissionProgram(startsAt: DateTime(2020))),
    ]) {
      test('al terminar la pausa vuelve a recibir solo ($phase)', () {
        fakeAsync((async) {
          status
            ..program = program
            ..status = DriverStatus(
              identity: IdentityState.verified,
              isActivated: true,
              pausedUntil: DateTime.now().add(
                const Duration(milliseconds: 200),
              ),
            );
          rebuild();
          users.emitDriver(profile());
          async.flushMicrotasks();
          expect(trips.isOpenWatched, isFalse);
          final end = DateTime.now().add(const Duration(milliseconds: 250));
          while (DateTime.now().isBefore(end)) {}
          async.elapse(const Duration(seconds: 1));
          expect(trips.isOpenWatched, isTrue);
          vm.dispose();
          async.flushMicrotasks();
        });
      });
    }

    test('cerrar la pantalla cancela el reloj del cambio de fase', () {
      fakeAsync((async) {
        status.status = DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          testerSince: DateTime.now().add(const Duration(days: 1)),
        );
        rebuild();
        users.emitDriver(profile());
        async.flushMicrotasks();
        final pending = async.pendingTimers.length;
        vm.dispose();
        expect(async.pendingTimers.length, lessThan(pending));
      });
    });
  });

  group('aceptar sin la identidad validada (002 RF-48)', () {
    Future<void> openWith(DriverStatus value) async {
      status.status = value;
      rebuild();
      await connected();
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      await settle();
    }

    for (final state in [
      IdentityState.unverified,
      IdentityState.rejected,
      IdentityState.inReview,
      IdentityState.blocked,
    ]) {
      test('${state.name}: ni acepta ni contraoferta en el servidor', () async {
        await openWith(DriverStatus(identity: state));
        await vm.accept.execute();
        expect(
          (vm.accept.result as Error).error,
          isA<IdentityRequiredException>().having(
            (e) => e.state,
            'state',
            state,
          ),
        );
        await vm.sendCounteroffer.execute(12000);
        expect(
          (vm.sendCounteroffer.result as Error).error,
          isA<IdentityRequiredException>(),
        );
        expect(trips.calls.where((c) => !c.startsWith('visto')), isEmpty);
        // La solicitud sigue en pantalla.
        expect(vm.selected?.id, 'a');
        expect(events, isEmpty);
      });
    }

    test('sin estado conocido pregunta al servidor', () async {
      final statuses = StreamController<DriverStatus>();
      addTearDown(statuses.close);
      status = _SlowStatus(statuses.stream);
      rebuild();
      await connected();
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      await vm.accept.execute();
      expect(trips.calls, contains('conductorAcepta:a'));
    });

    test('el servidor rechaza por la identidad: la solicitud sigue', () async {
      await openWith(verifiedStatus);
      trips.writeResult = const Result.error(
        IdentityRequiredException(IdentityState.inReview),
      );
      await vm.accept.execute();
      expect(
        (vm.accept.result as Error).error,
        isA<IdentityRequiredException>(),
      );
      expect(vm.selected?.id, 'a');
      expect(events, isEmpty);
    });
  });

  group('registro y tarjeta de propiedad (004 RF-25, RF-41)', () {
    final now = DateTime(2026, 12, 1);
    const approvedCar = VehicleCard(
      type: 'carro',
      plate: 'ABC123',
      state: CardState.approved,
    );

    Future<void> withStatus(
      DriverStatus value, {
      CommissionProgram program = CommissionProgram.none,
      DriverProfile? as,
    }) async {
      status
        ..status = value
        ..program = program;
      rebuild();
      await connected(as: as);
    }

    Future<void> open() async {
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      await settle();
    }

    test('el aviso del registro solo sin la aprobación', () async {
      await withStatus(const DriverStatus(identity: IdentityState.verified));
      expect(vm.registrationAlert, RegistrationState.unconfirmed);
      expect(vm.cardAlert, isNull);

      status.emit(
        const DriverStatus(
          identity: IdentityState.verified,
          registration: DriverRegistration(pending: true),
        ),
      );
      await settle();
      expect(vm.registrationAlert, RegistrationState.pending);

      status.emit(
        const DriverStatus(
          identity: IdentityState.verified,
          registration: DriverRegistration(
            rejection: IdentityRejection(byPhotos: false, reason: 'Placa'),
          ),
        ),
      );
      await settle();
      expect(vm.registrationAlert, RegistrationState.rejected);
      expect(vm.registrationRejection, 'Placa');

      status.emit(verifiedStatus.copyWithCard(cardInUse: true));
      await settle();
      expect(vm.registrationAlert, isNull);
    });

    test(
      'enviado antes de validarse: en revisión, no "Envía tu registro"',
      () async {
        await withStatus(
          DriverStatus(
            identity: IdentityState.inReview,
            registration: DriverRegistration(
              submittedAt: DateTime(2026, 12, 22),
            ),
          ),
        );
        expect(vm.registrationAlert, RegistrationState.pending);
      },
    );

    test(
      'enviado con la identidad bloqueada: solo la alerta de identidad',
      () async {
        await withStatus(
          DriverStatus(
            identity: IdentityState.blocked,
            registration: DriverRegistration(
              submittedAt: DateTime(2026, 12, 22),
            ),
          ),
        );
        expect(vm.registrationAlert, isNull);
        expect(vm.identityAlert, IdentityState.blocked);
      },
    );

    test('cargando: sin alerta de identidad (004 CA-17)', () async {
      status.status = DriverStatus.empty;
      rebuild();
      expect(vm.identityAlert, isNull);
      expect(vm.registrationAlert, isNull);
      await connected();
      expect(vm.identityAlert, IdentityState.unverified);
    });

    test('validado como cliente: sin alerta de identidad, solo el registro '
        '(004 RF-31, CA-17)', () async {
      await withStatus(
        const DriverStatus(
          identity: IdentityState.verified,
          accountRole: AccountRole.client,
        ),
      );
      expect(vm.identityAlert, isNull);
      expect(vm.registrationAlert, RegistrationState.unconfirmed);
    });

    test('sin validar ni registro: solo la alerta de identidad', () async {
      await withStatus(DriverStatus.empty);
      expect(vm.registrationAlert, isNull);
      expect(vm.cardAlert, isNull);
    });

    test('aprobado sin tarjeta: el aviso del vehículo en uso', () async {
      await withStatus(verifiedStatus, as: profile(vehicle: 'moto'));
      expect(vm.cardAlert?.type, 'moto');
      expect(vm.cardAlert?.state, CardState.none);

      status.emit(
        verifiedStatus.copyWithCard(
          cards: {
            'moto': const VehicleCard(type: 'moto', state: CardState.inReview),
          },
        ),
      );
      await settle();
      expect(vm.cardAlert?.state, CardState.inReview);

      // La aprobada que ya no es la de la placa del perfil: no cuenta.
      status.emit(
        verifiedStatus.copyWithCard(
          cards: {
            'moto': const VehicleCard(type: 'moto', state: CardState.approved),
          },
        ),
      );
      await settle();
      expect(vm.cardAlert?.state, CardState.none);

      status.emit(
        verifiedStatus.copyWithCard(
          cardInUse: true,
          cards: {'carro': approvedCar},
        ),
      );
      await settle();
      expect(vm.cardAlert, isNull);
    });

    test('exigencia apagada: el aviso no impide recibir ni aceptar', () async {
      await withStatus(
        verifiedStatus.copyWithCard(balance: 10000, firstTripPending: false),
        program: CommissionProgram(startsAt: now),
      );
      expect(vm.cardAlert, isNotNull);
      expect(trips.isOpenWatched, isTrue);
      await open();
      await vm.accept.execute();
      expect(trips.calls, contains('conductorAcepta:a'));
    });

    test('exigencia encendida en la fase previa: ve las abiertas, no acepta '
        'ni contraoferta', () async {
      await withStatus(
        verifiedStatus,
        program: const CommissionProgram(requiresCard: true),
      );
      expect(vm.requiresCard, isTrue);
      expect(trips.isOpenWatched, isTrue);
      await open();
      await vm.accept.execute();
      expect((vm.accept.result as Error).error, isA<CardRequiredException>());
      await vm.sendCounteroffer.execute(12000);
      expect(
        (vm.sendCounteroffer.result as Error).error,
        isA<CardRequiredException>(),
      );
      expect(trips.calls.where((c) => !c.startsWith('visto')), isEmpty);
      expect(vm.selected?.id, 'a');
    });

    test('exigencia encendida desde la entrada en vigor: no recibe', () async {
      await withStatus(
        verifiedStatus.copyWithCard(balance: 10000, firstTripPending: false),
        program: CommissionProgram(startsAt: now, requiresCard: true),
      );
      expect(trips.isOpenWatched, isFalse);
      expect(presence.published, isEmpty);

      status.emit(
        verifiedStatus.copyWithCard(
          balance: 10000,
          firstTripPending: false,
          cardInUse: true,
          cards: {'carro': approvedCar},
        ),
      );
      await settle();
      expect(trips.isOpenWatched, isTrue);
    });

    test('el servidor rechaza por la tarjeta: la solicitud sigue', () async {
      await withStatus(verifiedStatus);
      await open();
      trips.writeResult = const Result.error(CardRequiredException());
      await vm.accept.execute();
      expect((vm.accept.result as Error).error, isA<CardRequiredException>());
      expect(vm.selected?.id, 'a');
      expect(events, isEmpty);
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

      // Va de primera mientras es nueva, aunque haya otras más cerca.
      trips.emitOpen([request('a'), request('b'), request('d', lat: 10.02)]);
      await settle();
      expect(vm.requests.map((r) => r.id), ['d', 'a', 'b']);
      vm.openRequest(vm.requests.first);
      expect(news(), isEmpty);
      expect(vm.requests.map((r) => r.id), ['a', 'b', 'd']);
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
    Future<void> open([String id = 'a']) async {
      vm.openRequest(vm.requests.firstWhere((r) => r.id == id));
      await settle();
    }

    test('volver a abrirla reutiliza las rutas ya trazadas', () async {
      expect(routes.roadTraces, 2);
      vm.closeRequest();
      expect(vm.pickupRoute, isEmpty);
      await open();
      expect(routes.roadTraces, 2);
      expect(vm.pickupRoute, isNotEmpty);
      expect(vm.tripRoute, isNotEmpty);

      // Se movió más de 100 m: solo cambia la ruta hasta el cliente.
      vm.closeRequest();
      location.gps = const Coordinates(10.003, 10);
      await open();
      expect(routes.roadTraces, 3);
      expect(vm.pickupRoute.first, const Coordinates(10.003, 10));

      // Salió de la lista y volvió: se olvidó.
      vm.closeRequest();
      trips.emitOpen([]);
      await settle();
      trips.emitOpen([request('a')]);
      await settle();
      await open();
      expect(routes.roadTraces, 5);
    });

    test('sin ruta por calle no dibuja nada y la vuelve a pedir', () async {
      trips.emitOpen([request('b', lat: 10.002)]);
      await settle();
      routes.hasRoad = false;
      await open('b');
      expect(routes.roadTraces, 4);
      expect(vm.pickupRoute, isEmpty);
      vm.closeRequest();
      routes.hasRoad = true;
      await open('b');
      expect(routes.roadTraces, 6);
      expect(vm.pickupRoute, isNotEmpty);
    });

    setUp(() async {
      await connected();
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      await settle();
    });

    test('suma una vista y traza los dos tramos', () async {
      expect(trips.calls, ['visto:a']);
      expect(vm.pickupRoute.first, here);
      expect(vm.pickupRoute.last, const Coordinates(10.001, 10));
      expect(vm.tripRoute.last, const Coordinates(10.1, 10.1));
      vm.closeRequest();
      vm.openRequest(vm.requests.single);
      await settle();
      expect(trips.calls, ['visto:a']);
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

      expect(vm.requests, isEmpty);
      trips.emitOpen([request('a')]);
      await settle();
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
      // El valor que vio: si el cliente lo cambió, el servidor no la asigna.
      expect(trips.lastSeenFare, 10000);
      expect(events.whereType<TripAssigned>().map((e) => e.requestId), ['a']);
    });

    test('tras tomar el viaje no vuelve a figurar disponible', () async {
      await vm.accept.execute();
      presence.published.clear();
      await vm.refreshPosition();
      expect(presence.published, isEmpty);
    });

    test('si no puede aceptar, la tarjeta sigue y no navega', () async {
      trips.writeResult = const Result.error(
        DriverNotAllowedException('Tu identidad aún no está validada.'),
      );
      await vm.accept.execute();
      await settle();
      expect(
        (vm.accept.result as Error).error,
        isA<DriverNotAllowedException>(),
      );
      expect(vm.selected, isNotNull);
      expect(events, isEmpty);
    });

    test('otro la aceptó primero: se cierra, sale de la lista y avisa '
        'una sola vez', () async {
      trips.writeResult = const Result.error(RequestUnavailableException());
      await vm.accept.execute();
      expect(
        (vm.accept.result as Error).error,
        isA<RequestUnavailableException>(),
      );
      expect(vm.selected, isNull);
      expect(vm.requests, isEmpty);
      // El servidor confirma después: la pantalla ya lo explicó.
      trips.emitAvailability(RequestAvailability.unavailable);
      trips.emitOpen([]);
      await settle();
      expect(events, isEmpty);
    });

    test('la cancelan mientras acepta: un solo aviso, el de aceptar', () async {
      trips.writeResult = const Result.error(RequestUnavailableException());
      final accepting = vm.accept.execute();
      trips.emitAvailability(RequestAvailability.cancelledByClient);
      await accepting;
      await settle();
      expect(vm.accept.error, isTrue);
      expect(vm.selected, isNull);
      expect(events, isEmpty);
    });

    test('ofertar sobre una ya tomada la cierra y avisa una vez', () async {
      trips.writeResult = const Result.error(RequestUnavailableException());
      await vm.sendCounteroffer.execute(12000);
      trips.emitAvailability(RequestAvailability.unavailable);
      await settle();
      expect(vm.selected, isNull);
      expect(vm.requests, isEmpty);
      expect(events.single, isA<RequestClosed>());
    });

    test('se pierde una y las demás siguen en la lista', () async {
      trips.emitOpen([request('a'), request('b', lat: 10.002)]);
      await settle();
      trips.emitAvailability(RequestAvailability.unavailable);
      await settle();
      expect(vm.selected, isNull);
      expect(vm.requests.map((r) => r.id), ['b']);
      await open('b');
      expect(vm.selected!.id, 'b');
      await vm.accept.execute();
      await settle();
      expect((events.last as TripAssigned).requestId, 'b');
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

  group('comisión (spec 001): modo nuevo para este conductor', () {
    final past = DateTime(2026, 12, 1);
    const verified = DriverStatus(
      identity: IdentityState.verified,
      isActivated: true,
      balance: 10000,
      firstTripPending: false,
    );

    Future<void> commission(DriverStatus value) async {
      status.emitProgram(CommissionProgram(startsAt: past));
      status.emit(value);
      await settle();
    }

    test('antes de que rija: sin avisos de saldo', () async {
      status.emit(DriverStatus.empty);
      await connected(as: profile());
      expect(vm.commissionMode, isFalse);
      expect(presence.published, [here]);
      expect(vm.showLowBalance, isFalse);
      expect(vm.firstTripNotice, isFalse);
    });

    test('publica solo si puede recibir', () async {
      await commission(const DriverStatus(identity: IdentityState.inReview));
      // Membresía vencida: hoy lo desconectaría.
      await connected();
      expect(presence.published, isEmpty);
      expect(trips.isOpenWatched, isFalse);

      status.emit(verified);
      await settle();
      expect(presence.published, [here]);
      expect(trips.isOpenWatched, isTrue);
      expect(users.driverCalls, isNot(contains('desconectar')));
    });

    test('sin saldo sigue recibiendo y apareciendo (RF-16), con el aviso '
        'fijo (RF-22)', () async {
      await commission(
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          balance: 1999,
          firstTripPending: false,
        ),
      );
      await connected(as: profile());
      expect(presence.published, [here]);
      expect(vm.showLowBalance, isTrue);
      status.emit(verified);
      await settle();
      expect(vm.showLowBalance, isFalse);
    });

    test('primera carrera: avisa que no paga comisión (RF-58)', () async {
      await commission(
        const DriverStatus(identity: IdentityState.verified, isActivated: true),
      );
      await connected(as: profile());
      expect(vm.firstTripNotice, isTrue);
      expect(vm.showLowBalance, isFalse);
    });

    test(
      'sin saldo para esta: no la toma y la tarjeta sigue (RF-19)',
      () async {
        await commission(verified);
        await connected(as: profile());
        trips.emitOpen([request('a')]);
        await settle();
        vm.openRequest(vm.requests.single);
        trips.writeResult = const Result.error(
          InsufficientBalanceException(2500),
        );
        await vm.accept.execute();
        await settle();
        expect(
          (vm.accept.result as Error).error,
          isA<InsufficientBalanceException>().having(
            (e) => e.required,
            'required',
            2500,
          ),
        );
        expect(vm.selected?.id, 'a');
        expect(vm.requests, hasLength(1));
        expect(events, isEmpty);
      },
    );

    test('valor cambiado: no se asigna y queda la tarjeta (RF-55)', () async {
      await commission(verified);
      await connected(as: profile());
      trips.emitOpen([request('a')]);
      await settle();
      vm.openRequest(vm.requests.single);
      trips.writeResult = const Result.error(FareChangedException(12000));
      await vm.accept.execute();
      await settle();
      expect((vm.accept.result as Error).error, isA<FareChangedException>());
      expect(vm.selected?.id, 'a');
      expect(events, isEmpty);
    });

    test('completó la primera y no ha recargado: lo lleva a recargar '
        '(RF-59)', () async {
      wallet.movements = const [
        WalletMovement(
          id: 'comision_s0',
          type: WalletMovementType.firstTrip,
          amount: 0,
        ),
      ];
      await commission(
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          firstTripPending: false,
        ),
      );
      await connected(as: profile());
      expect(events.whereType<FirstTripCompleted>(), hasLength(1));
      // Una vez por pantalla.
      status.emit(
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          firstTripPending: false,
          balance: 100,
        ),
      );
      await settle();
      expect(events.whereType<FirstTripCompleted>(), hasLength(1));
    });

    test('ya recargó alguna vez: no repite el aviso de la primera', () async {
      wallet.movements = const [
        WalletMovement(
          id: 'c',
          type: WalletMovementType.commission,
          amount: -600,
        ),
        WalletMovement(
          id: 'r',
          type: WalletMovementType.recharge,
          amount: 10000,
        ),
        WalletMovement(id: 'p', type: WalletMovementType.firstTrip, amount: 0),
      ];
      await commission(
        const DriverStatus(
          identity: IdentityState.verified,
          isActivated: true,
          firstTripPending: false,
          balance: 1500,
        ),
      );
      await connected(as: profile());
      expect(events.whereType<FirstTripCompleted>(), isEmpty);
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

/// El programa llega cuando lo manda la prueba.
class _SlowProgram extends FakeDriverStatusRepository {
  _SlowProgram(this._program, DriverStatus status) : super(status: status);

  final Stream<CommissionProgram> _program;

  @override
  Stream<CommissionProgram> watchProgram() => _program;
}

/// El estado del conductor no llega (sin red ni caché).
class _SlowStatus extends FakeDriverStatusRepository {
  _SlowStatus(this._status);

  final Stream<DriverStatus> _status;

  @override
  Stream<DriverStatus> watch(String uid) => _status;
}

extension on DriverStatus {
  DriverStatus copyWithCard({
    bool? cardInUse,
    Map<String, VehicleCard>? cards,
    int? balance,
    bool? firstTripPending,
  }) => DriverStatus(
    identity: identity,
    isActivated: isActivated,
    registration: registration,
    balance: balance ?? this.balance,
    firstTripPending: firstTripPending ?? this.firstTripPending,
    cardInUse: cardInUse ?? this.cardInUse,
    cards: cards ?? this.cards,
  );
}
