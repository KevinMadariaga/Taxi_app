import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/casos_uso/buscar_destinos_usecase.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/entidades/ubicacion_entity.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/lugares_repository.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/ubicaciones_repository.dart';
import 'package:taxi_app/data/repositories/place_search/place_search_repository_legacy.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

class _Places implements LugaresRepository {
  @override
  Future<List<UbicacionEntity>> buscar(String query) async => const [
    UbicacionEntity(nombre: 'UFPS', direccion: 'Vía Acolsure', placeId: 'p1'),
  ];

  @override
  Future<UbicacionEntity?> detalle(String placeId) async => placeId == 'p1'
      ? const UbicacionEntity(
          nombre: 'UFPS',
          direccion: 'Vía Acolsure',
          position: LatLng(8.24, -73.32),
        )
      : null;
}

class _NoSaved implements UbicacionesRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      Future.value(const <UbicacionEntity>[]);
}

void main() {
  final places = _Places();
  final repo = PlaceSearchRepositoryLegacy(
    places: places,
    search: BuscarDestinosUseCase(_NoSaved(), places),
  );

  test('search convierte las sugerencias de Places', () async {
    final result = await repo.search('ufps');
    final found = (result as Ok<List<PlaceSuggestion>>).value;
    expect(found.single.name, 'UFPS');
    expect(found.single.placeId, 'p1');
    expect(found.single.position, isNull);
  });

  test('resolve pide el detalle cuando no hay coordenadas', () async {
    final result = await repo.resolve(
      const PlaceSuggestion(name: 'UFPS', address: '', placeId: 'p1'),
    );
    expect((result as Ok<Coordinates?>).value, const Coordinates(8.24, -73.32));
  });

  test('resolve sin placeId ni coordenadas devuelve null', () async {
    final result = await repo.resolve(
      const PlaceSuggestion(name: 'x', address: ''),
    );
    expect((result as Ok<Coordinates?>).value, isNull);
  });
}
