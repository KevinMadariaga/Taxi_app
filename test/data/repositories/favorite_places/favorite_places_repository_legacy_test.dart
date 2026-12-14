import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/entidades/ubicacion_entity.dart';
import 'package:taxi_app/caracteristicas/seleccion_destino/dominio/repositorios/ubicaciones_repository.dart';
import 'package:taxi_app/data/repositories/favorite_places/favorite_places_repository_legacy.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/result.dart';

class _LegacyFavorites implements UbicacionesRepository {
  final saved = <Map<String, Object>>[];
  final removed = <String>[];
  bool signedIn = true;

  @override
  Future<List<UbicacionEntity>> favoritos({int? limit}) async {
    if (!signedIn) throw StateError('No hay usuario autenticado.');
    return const [
      UbicacionEntity(
        id: 'f1',
        nombre: '',
        direccion: 'Cra 7 #1-2',
        position: LatLng(1, 2),
      ),
      UbicacionEntity(id: 'f2', nombre: 'Casa', direccion: ''),
    ];
  }

  @override
  Future<String> guardarFavorito({
    required String nombre,
    required String direccion,
    required LatLng ubicacion,
    required String tipo,
  }) async {
    saved.add({
      'nombre': nombre,
      'direccion': direccion,
      'ubicacion': ubicacion,
      'tipo': tipo,
    });
    return 'nuevo';
  }

  @override
  Future<void> eliminarFavorito(String id) async => removed.add(id);

  @override
  Future<List<UbicacionEntity>> todasLasGuardadas() async => const [];
}

void main() {
  late _LegacyFavorites legacy;
  late FavoritePlacesRepositoryLegacy repo;

  setUp(() {
    legacy = _LegacyFavorites();
    repo = FavoritePlacesRepositoryLegacy(legacy: legacy);
  });

  test('getAll traduce y rellena nombre/dirección vacíos como antes', () async {
    final places = (await repo.getAll() as Ok).value;
    expect(places[0].name, 'Favorito');
    expect(places[0].position, const Coordinates(1, 2));
    expect(places[1].address, 'Casa');
    expect(places[1].position, isNull);
  });

  test('add guarda con tipo "Favorito" y devuelve el id', () async {
    final result = await repo.add(
      name: 'Casa',
      address: 'Cra 7',
      position: const Coordinates(1, 2),
    );
    expect((result as Ok).value, 'nuevo');
    expect(legacy.saved.single['tipo'], 'Favorito');
    expect(legacy.saved.single['ubicacion'], const LatLng(1, 2));
  });

  test('sin sesión: Result.error, nunca lanza', () async {
    legacy.signedIn = false;
    expect(await repo.getAll(), isA<Error>());
  });

  test('remove delega el id', () async {
    expect(await repo.remove('f1'), isA<Ok>());
    expect(legacy.removed, ['f1']);
  });
}
