import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/entidades/ubicacion_entity.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/historial_destinos_repository.dart';
import 'package:taxi_app/data/repositories/recent_places/recent_places_repository_legacy.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/recent_place.dart';
import 'package:taxi_app/utils/result.dart';

class _History implements HistorialDestinosRepository {
  _History(this.entries, {this.fail = false});
  final List<UbicacionEntity> entries;
  final bool fail;

  @override
  Future<List<UbicacionEntity>> obtener() async {
    if (fail) throw StateError('sin sesión');
    return entries;
  }

  final saved = <UbicacionEntity>[];

  @override
  Future<void> registrar(UbicacionEntity destino) async => saved.add(destino);
}

void main() {
  test('convierte el historial y descarta entradas sin coordenadas', () async {
    final repo = RecentPlacesRepositoryLegacy(
      legacy: _History(const [
        UbicacionEntity(
          nombre: 'UFPS Ocaña',
          direccion: 'Vía Acolsure',
          position: LatLng(8.24, -73.32),
        ),
        UbicacionEntity(nombre: 'Sin punto', direccion: 'x'),
        UbicacionEntity(
          nombre: '',
          direccion: 'Calle 10',
          position: LatLng(8.25, -73.35),
        ),
      ]),
    );
    final result = await repo.getRecent();
    final places = (result as Ok).value;
    expect(places.map((p) => p.name), ['UFPS Ocaña', 'Calle 10']);
    expect(places.first.position, const Coordinates(8.24, -73.32));
  });

  test('un error del historial llega como Result.error', () async {
    final repo = RecentPlacesRepositoryLegacy(legacy: _History([], fail: true));
    expect(await repo.getRecent(), isA<Error>());
  });

  test('add lo guarda en el historial con la misma clave de siempre', () async {
    final history = _History([]);
    final result = await RecentPlacesRepositoryLegacy(legacy: history).add(
      const RecentPlace(
        name: 'Parque',
        address: 'Centro',
        position: Coordinates(8.24, -73.35),
      ),
    );
    expect(result, isA<Ok<void>>());
    final saved = history.saved.single;
    expect(saved.nombre, 'Parque');
    expect(saved.direccion, 'Centro');
    expect(saved.position, const LatLng(8.24, -73.35));
    expect(saved.tipo, 'reciente');
  });
}
