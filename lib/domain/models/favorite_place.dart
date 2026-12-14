import 'coordinates.dart';

/// Lugar favorito del usuario (`usuarios/{uid}/favoritos/{id}`).
class FavoritePlace {
  const FavoritePlace({
    required this.id,
    required this.name,
    required this.address,
    this.position,
  });

  final String id;
  final String name;
  final String address;

  /// `null` en favoritos viejos sin coordenadas.
  final Coordinates? position;
}
