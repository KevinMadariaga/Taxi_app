import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/data/repositories/user/user_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/ui/client_home/view_models/client_home_view_model.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_auth_repository.dart';
import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_session_repository.dart';
import '../../../../testing/fakes/fake_user_repository.dart';

const _home = Coordinates(4.6097, -74.0817);
// ~11 m: dentro del umbral, cuenta como la misma ubicación.
const _nearHome = Coordinates(4.6098, -74.0817);
// ~1,1 km: ubicación nueva.
const _office = Coordinates(4.6197, -74.0817);

/// Firestore sin red: `set()` no completa nunca.
class _OfflineUsers extends FakeUserRepository {
  _OfflineUsers() : super(user: fakeAppUser());

  @override
  Future<Result<void>> updateLocation(String uid, Coordinates position) =>
      Completer<Result<void>>().future;
}

void main() {
  late FakeAuthRepository auth;
  late FakeUserRepository users;
  late FakeSessionRepository session;
  late FakeLocationRepository location;
  late FakeFavoritePlacesRepository favorites;

  ClientHomeViewModel build({UserRepository? userRepo}) => ClientHomeViewModel(
    auth: auth,
    users: userRepo ?? users,
    session: session,
    location: location,
    favorites: favorites,
  );

  setUp(() {
    auth = FakeAuthRepository()..currentUserId = 'u1';
    users = FakeUserRepository(user: fakeAppUser(firstName: 'Ana'));
    session = FakeSessionRepository();
    location = FakeLocationRepository();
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
      'ubicación nueva: la muestra, la recuerda y la guarda en el perfil',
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
        expect(users.savedLocations, [_office]);
      },
    );

    test('misma ubicación (< 35 m): conserva la mostrada, sin aviso', () async {
      location
        ..lastKnown = _home
        ..gps = _nearHome;
      final vm = build();
      await vm.refreshLocation.execute();

      expect(vm.currentLocation, _home);
      expect(vm.locationWasUpdated, isFalse);
      expect(users.savedLocations, [_home]);
    });

    test('sin GPS: se queda con la última guardada', () async {
      location.lastKnown = _home;
      final vm = build();
      await vm.refreshLocation.execute();
      expect(vm.currentLocation, _home);
      expect(users.savedLocations, isEmpty);
    });

    test(
      'sin red: no se queda buscando aunque Firestore no confirme',
      () async {
        location.gps = _office;
        final vm = build(userRepo: _OfflineUsers());
        await vm.refreshLocation.execute().timeout(const Duration(seconds: 1));
        expect(vm.isLocating, isFalse);
        expect(vm.refreshLocation.running, isFalse);
        expect(vm.currentLocation, _office);
      },
    );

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
    test('addFavorite crea, recarga y devuelve el id', () async {
      final vm = build();
      await vm.addFavorite.execute((
        name: 'Trabajo',
        address: 'Calle 100',
        position: _office,
      ));
      expect((vm.addFavorite.result as Ok<String>).value, 'fav1');
      expect(vm.favorites.first.name, 'Trabajo');
    });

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
}
