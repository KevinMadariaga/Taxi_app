import 'coordinates.dart';

/// Resultado de buscar un lugar por texto. Los de Google Places llegan sin
/// [position] (solo [placeId]) y se resuelven al elegirlos.
class PlaceSuggestion {
  const PlaceSuggestion({
    required this.name,
    required this.address,
    this.placeId,
    this.position,
  });

  final String name;
  final String address;
  final String? placeId;
  final Coordinates? position;
}
