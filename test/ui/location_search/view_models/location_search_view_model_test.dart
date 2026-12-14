import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/favorite_place.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/ui/location_search/view_models/location_search_view_model.dart';
import 'package:taxi_app/utils/result.dart';

import '../../../../testing/fakes/fake_favorite_places_repository.dart';
import '../../../../testing/fakes/fake_location_repository.dart';
import '../../../../testing/fakes/fake_place_search_repository.dart';
import '../../../../testing/fakes/fake_recent_places_repository.dart';

const _here = Coordinates(8.2488, -73.3471);
const _ufps = Coordinates(8.2401, -73.3195);

void main() {
  late FakeLocationRepository location;
  late FakeFavoritePlacesRepository favorites;
  late FakeRecentPlacesRepository recent;
  late FakePlaceSearchRepository search;

  LocationSearchViewModel build({Coordinates? current}) =>
      LocationSearchViewModel(
        location: location,
        favorites: favorites,
        recentPlaces: recent,
        placeSearch: search,
        currentLocation: current,
      );

  setUp(() {
    location = FakeLocationRepository(lastKnown: _here);
    favorites = FakeFavoritePlacesRepository(
      places: [
        const FavoritePlace(
          id: 'f1',
          name: 'Casa',
          address: 'Cra 7',
          position: _here,
        ),
        // Favorito viejo sin coordenadas: no sirve como recogida.
        const FavoritePlace(id: 'f2', name: 'Viejo', address: 'x'),
      ],
    );
    recent = FakeRecentPlacesRepository(
      places: [
        const RecentPlace(
          name: 'UFPS',
          address: 'Vía Acolsure',
          position: _ufps,
        ),
      ],
    );
    search = FakePlaceSearchRepository(
      places: [
        const PlaceSuggestion(
          name: 'UFPS Ocaña',
          address: 'Vía Acolsure',
          placeId: 'p1',
        ),
        const PlaceSuggestion(
          name: 'Parque',
          address: 'Centro',
          position: _here,
        ),
      ],
      resolved: _ufps,
    );
  });

  test(
    'load trae favoritos con coordenadas, recientes y la dirección actual',
    () async {
      final vm = build();
      await vm.load.execute();
      expect(vm.favorites.map((f) => f.id), ['f1']);
      expect(vm.recentPlaces.single.name, 'UFPS');
      expect(vm.currentLocation, _here);
      expect(vm.currentAddress, isNotNull);
    },
  );

  test('busca solo cuando se deja de escribir', () {
    fakeAsync((async) {
      final vm = build();
      vm.search('u');
      vm.search('uf');
      vm.search('ufps');
      expect(vm.isSearching, isTrue);
      async.elapse(LocationSearchViewModel.searchDebounce);
      async.flushMicrotasks();
      expect(search.queries, ['ufps']);
      expect(vm.suggestions.single.name, 'UFPS Ocaña');
      expect(vm.isSearching, isFalse);
    });
  });

  test('borrar el texto vuelve a las secciones y descarta la búsqueda', () {
    fakeAsync((async) {
      final vm = build();
      vm.search('ufps');
      vm.search('');
      async.elapse(LocationSearchViewModel.searchDebounce);
      async.flushMicrotasks();
      expect(search.queries, isEmpty);
      expect(vm.query, isEmpty);
      expect(vm.suggestions, isEmpty);
    });
  });

  test('resolve: Places sin coordenadas pide el detalle', () async {
    final vm = build();
    await vm.resolve.execute(
      const PlaceSuggestion(name: 'UFPS', address: '', placeId: 'p1'),
    );
    expect((vm.resolve.result as Ok<Coordinates?>).value, _ufps);
  });

  test('addFavorite guarda y recarga la lista', () async {
    final vm = build();
    await vm.load.execute();
    await vm.addFavorite.execute((
      name: 'Trabajo',
      address: 'Calle 10',
      position: _ufps,
    ));
    expect(vm.addFavorite.result, isA<Ok<void>>());
    expect(vm.favorites.map((f) => f.name), ['Trabajo', 'Casa']);
  });

  test('pastePosition lee coordenadas del texto pegado', () async {
    search.pasted = _ufps;
    final vm = build();
    await vm.pastePosition.execute('https://maps.app.goo.gl/abc');
    expect((vm.pastePosition.result as Ok<Coordinates?>).value, _ufps);
  });

  test('remember guarda en recientes, salvo la ubicación actual', () async {
    final vm = build();
    vm.remember((
      position: _here,
      name: 'Ubicación actual',
      address: '',
      isCurrentLocation: true,
    ));
    vm.remember((
      position: _here,
      name: 'Parque',
      address: 'Centro',
      isCurrentLocation: false,
    ));
    await Future<void>.delayed(Duration.zero);
    expect(recent.places.map((p) => p.name), ['Parque', 'UFPS']);
  });
}
