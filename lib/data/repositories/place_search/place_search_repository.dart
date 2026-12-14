import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';
import 'package:taxi_app/utils/result.dart';

/// Búsqueda de lugares por texto dentro de Ocaña.
abstract class PlaceSearchRepository {
  Future<Result<List<PlaceSuggestion>>> search(String query);

  /// Coordenadas de [suggestion]: las que ya trae o, si es de Google Places,
  /// las del detalle del lugar. `null` si no se pudieron obtener.
  Future<Result<Coordinates?>> resolve(PlaceSuggestion suggestion);

  /// Coordenadas de un texto pegado: "lat, lng" o un link de Google Maps
  /// (también los cortos `maps.app.goo.gl`). `null` si no trae ninguna.
  Future<Result<Coordinates?>> positionFromText(String text);
}
