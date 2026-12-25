import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/pending_trip.dart';
import 'package:taxi_app/ui/client_home/view_models/client_home_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_driver_status_repository.dart';
import '../../../../testing/fakes/fake_identity_repository.dart';
import '../../../../testing/fakes/fake_external_apps_repository.dart';
import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_support_chat_repository.dart';
import '../../../../testing/fakes/fake_trip_repository.dart';
import '../../../../testing/fakes/fake_trip_request_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

const _home = Coordinates(4.6097, -74.0817);
// ~11 m: dentro del umbral, cuenta como la misma ubicación.
const _nearHome = Coordinates(4.6098, -74.0817);
// ~1,1 km: ubicación nueva.
const _office = Coordinates(4.6197, -74.0817);

/// Firestore sin red: `set()` no completa nunca.
/// GPS que tarda: responde cuando el test completa el future.
class _SlowGps extends FakeLocationRepository {
  _SlowGps(this._gps);
  final Future<Coordinates?> _gps;

  @override
  Future<Coordinates?> currentPosition() => _gps;
}

void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeTripRepository trips;
  late FakeTripRequestRepository requests;
  late FakeSessionRepository session;
  late FakeSupportChatRepository support;
  late FakeLocationRepository location;
  late FakeFavoritePlacesRepository favorites;
  late FakeExternalAppsRepository externalApps;

  ClientHomeViewModel build({
    UserRepository? userRepo,
    FakeLocationRepository? locationRepo,
  }) => ClientHomeViewModel(
    auth: auth,
    users: userRepo ?? users,
    session: session,
    location: locationRepo ?? location,
    favorites: favorites,
    externalApps: externalApps,
    trips: trips,
    requests: requests,
    support: support,
    status: FakeDriverStatusRepository(),
    identity: FakeIdentityRepository(),
  );

  setUp(() {
    trips = FakeTripRepository();
    requests = FakeTripRequestRepository();
    auth = FakeAuthRepository()..currentUserId = 'u1';
    users = FakeUserRepository(user: fakeAppUser(firstName: 'Ana'));
    session = FakeSessionRepository();
    support = FakeSupportChatRepository();
    location = FakeLocationRepository();
    externalApps = FakeExternalAppsRepository();
    favorites = FakeFavoritePlacesRepository(
      places: [const FavoritePlace(id: 'f1', name: 'Casa', address: 'Cra 7')],
    );
  });

  group('load', () {
    test(
      'muestra el nombre de Firestore, lo guarda y carga favoritos',
      () async {
        session.name = 'Viejo';
        final vm = build();
        await vm.load.execute();

        expect(vm.clientName, 'Ana');
        expect(session.name, 'Ana');
        expect(vm.favorites.map((f) => f.id), ['f1']);
        expect(vm.load.completed, isTrue);
      },
    );

    test('sin red se queda con el nombre guardado en el teléfono', () async {
      session.name = 'Ana guardada';
      users.user = null;
      final vm = build();
      await vm.load.execute();
      expect(vm.clientName, 'Ana guardada');
    });

    test('el nombre editado en el perfil llega en vivo', () async {
      final vm = build();
      await vm.load.execute();
      session.emitName('Ana María');
      await Future<void>.delayed(Duration.zero);
      expect(vm.clientName, 'Ana María');
    });

    test(
      'si fallan los favoritos, load termina con error sin lanzar',
      () async {
        favorites.failWith = const NoConnectionException();
        final vm = build();
        await vm.load.execute();
        expect(vm.load.error, isTrue);
        expect(vm.clientName, 'Ana');
      },
    );
  });

  group('refreshLocation', () {
    test(
      'ubicación nueva: la muestra y la recuerda solo en el teléfono',
      () async {
        location
          ..lastKnown = _home
          ..gps = _office;
        final vm = build();
        await vm.refreshLocation.execute();

        expect(vm.currentLocation, _office);
        expect(vm.locationWasUpdated, isTrue);
        expect(vm.isLocating, isFalse);
        expect(location.lastKnown, _office);
      },
    );

    test('muestra el aviso mientras el GPS busca', () async {
      final gps = Completer<Coordinates?>();
      final vm = build(locationRepo: _SlowGps(gps.future));
      final running = vm.refreshLocation.execute();
      await Future<void>.delayed(Duration.zero);
      expect(vm.isLocating, isTrue);

      gps.complete(_office);
      await running;
      expect(vm.isLocating, isFalse);
      expect(vm.currentLocation, _office);
    });

    test('resuelve la dirección de recogida en segundo plano', () async {
      location.gps = _office;
      location.address = 'Calle 11 # 12-30';
      final vm = build();
      expect(vm.pickupAddress, isNull);
      await vm.refreshLocation.execute();
      await Future<void>.delayed(Duration.zero);
      expect(vm.pickupAddress, 'Calle 11 # 12-30');

      // Punto nuevo: descarta la dirección anterior hasta tener la suya.
      location.address = 'Cra 7';
      vm.setManualPickup(_home, name: 'Casa');
      expect(vm.pickupAddress, isNull);
      await Future<void>.delayed(Duration.zero);
      expect(vm.pickupAddress, 'Cra 7');
    });

    test(
      'con una ubicación ya mostrada actualiza sin "Buscando ubicación"',
      () async {
        final gps = Completer<Coordinates?>();
        final vm = build(locationRepo: _SlowGps(gps.future));
        vm.setManualPickup(_home, name: null);
        final pending = vm.refreshLocation.execute();
        await Future<void>.delayed(Duration.zero);
        expect(vm.isLocating, isFalse);
        gps.complete(_office);
        await pending;
        expect(vm.currentLocation, _office);
      },
    );

    test(
      'punto elegido a mano: el GPS no lo cambia hasta volver al GPS',
      () async {
        location.gps = _office;
        final vm = build();
        vm.setManualPickup(_home, name: 'Casa');
        await vm.refreshLocation.execute();
        expect(vm.currentLocation, _home);
        expect(vm.manualPickupName, 'Casa');

        vm.setManualPickup(_home, name: null);
        await vm.forceRefreshLocation.execute();
        expect(vm.currentLocation, _office);
        expect(vm.manualPickupName, isNull);
      },
    );

    test('elige un punto mientras el GPS busca: el GPS no lo pisa', () async {
      final gps = Completer<Coordinates?>();
      final vm = build(locationRepo: _SlowGps(gps.future));
      final running = vm.refreshLocation.execute();
      await Future<void>.delayed(Duration.zero);

      vm.setManualPickup(_home, name: 'Terminal');
      gps.complete(_office);
      await running;

      expect(vm.currentLocation, _home);
      expect(vm.manualPickupName, 'Terminal');
      // "Ubicación actual" sigue siendo la del GPS.
      expect(vm.gpsLocation, _office);

      vm.followGps();
      expect(vm.currentLocation, _office);
      expect(vm.manualPickupName, isNull);
    });

    test(
      'volver al GPS sin posición: busca en vez de quedarse con el punto',
      () {
        final vm = build();
        vm.setManualPickup(_home, name: 'Terminal');
        vm.followGps();
        expect(vm.currentLocation, isNull);
        expect(vm.manualPickupName, isNull);
      },
    );

    test('sin red no guarda "sin dirección" y reintenta', () async {
      location
        ..gps = _office
        ..address = textoSinDireccion;
      final vm = build();
      await vm.refreshLocation.execute();
      await Future<void>.delayed(Duration.zero);
      expect(vm.pickupAddress, isNull);

      location.address = 'Calle 11 # 12-30';
      await vm.loadFavorites.execute();
      await Future<void>.delayed(Duration.zero);
      expect(vm.pickupAddress, 'Calle 11 # 12-30');
      expect(await vm.pickupAddressFor(_office), 'Calle 11 # 12-30');
    });

    test('misma ubicación (< 35 m): conserva la mostrada, sin aviso', () async {
      location
        ..lastKnown = _home
        ..gps = _nearHome;
      final vm = build();
      await vm.refreshLocation.execute();

      expect(vm.currentLocation, _home);
      expect(vm.locationWasUpdated, isFalse);
    });

    test('sin GPS: se queda con la última guardada', () async {
      location.lastKnown = _home;
      final vm = build();
      await vm.refreshLocation.execute();
      expect(vm.currentLocation, _home);
    });

    test('forceRefreshLocation actualiza aunque esté cerca', () async {
      location
        ..lastKnown = _home
        ..gps = _nearHome;
      final vm = build();
      await vm.refreshLocation.execute();
      await vm.forceRefreshLocation.execute();
      expect(vm.currentLocation, _nearHome);
      expect(vm.locationWasUpdated, isTrue);
    });
  });

  group('favoritos', () {
    test('removeFavorite lo quita de la lista', () async {
      final vm = build();
      await vm.load.execute();
      await vm.removeFavorite.execute('f1');
      expect(vm.favorites, isEmpty);
    });

    test('si falla, la lista no cambia y el Command queda en error', () async {
      final vm = build();
      await vm.load.execute();
      favorites.failWith = const NoConnectionException();
      await vm.removeFavorite.execute('f1');
      expect(vm.removeFavorite.error, isTrue);
      expect(vm.favorites, hasLength(1));
    });
  });

  test('al cerrar deja de escuchar el nombre', () async {
    final vm = build();
    await vm.load.execute();
    vm.dispose();
    session.emitName('Otro');
    await Future<void>.delayed(Duration.zero);
    expect(vm.clientName, 'Ana');
  });

  test('la bienvenida sale solo la primera vez', () async {
    final vm = build();
    expect(await vm.shouldShowWelcome(), isTrue);
    expect(await vm.shouldShowWelcome(), isFalse);
  });

  test('contactAdvertising abre WhatsApp al número de Ride', () async {
    final vm = build();
    expect(await vm.contactAdvertising('Hola'), isTrue);
    expect(externalApps.opened.single.phone, '573151770319');
    expect(externalApps.opened.single.message, 'Hola');
  });

  test('viajes andando, y cancelar uno que un conductor ya aceptó', () async {
    final vm = build();
    addTearDown(vm.dispose);
    await vm.load.execute();
    const trip = PendingTrip(id: 'p1', kind: PendingTripKind.scheduled);
    requests.emitPending(const [trip]);
    await pumpEventQueue();
    expect(vm.pendingTrips, [trip]);

    requests.writeResult = const Result.error(AppException('Ya lo aceptaron'));
    await vm.cancelPendingTrip.execute('p1');
    expect(requests.calls, ['cancelarPendiente:p1']);
    expect(vm.cancelPendingTrip.error, isTrue);
  });

  test('calificación pendiente: null si no hay o si falla', () async {
    final vm = build();
    addTearDown(vm.dispose);
    expect(await vm.unratedTripId(), isNull);
    trips.unrated = 'v1';
    expect(await vm.unratedTripId(), 'v1');
    trips.fail = true;
    expect(await vm.unratedTripId(), isNull);
  });

  test('avisa las respuestas de soporte mientras el inicio existe', () async {
    final vm = build();
    await vm.load.execute();
    expect(support.watching, 'u1');
    vm.dispose();
    expect(support.watching, isNull);
  });
}
