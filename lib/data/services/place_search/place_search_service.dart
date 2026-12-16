import 'package:cloud_functions/cloud_functions.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/place_suggestion.dart';

/// Direcciones de Google Places dentro de Ocaña.
///
/// La key vive solo en el servidor (`searchPlacesOcana` y `getPlaceDetails`,
/// `functions/index.js`). Si fallan o tardan, no hay resultados.
class PlaceSearchService {
  static final _functions = FirebaseFunctions.instance;

  static Future<Map<dynamic, dynamic>?> _call(
    String function,
    Map<String, dynamic> data,
  ) async {
    try {
      final result = await _functions
          .httpsCallable(function)
          .call<Object?>(data)
          .timeout(const Duration(seconds: 6));
      return result.data as Map?;
    } catch (_) {
      return null;
    }
  }

  /// Sin coordenadas: se piden con [details] al elegir una.
  Future<List<PlaceSuggestion>> search(String query) async {
    final text = query.trim();
    if (text.length < 2) return const [];
    final data = await _call('searchPlacesOcana', {'query': text});
    final predictions = data?['predictions'];
    if (predictions is! List) return const [];
    String field(Map<dynamic, dynamic> p, String key) => '${p[key] ?? ''}';
    return [
      for (final p in predictions.whereType<Map<dynamic, dynamic>>())
        if (field(p, 'placeId').isNotEmpty)
          PlaceSuggestion(
            name: field(p, 'mainText'),
            address: field(p, 'secondaryText').isEmpty
                ? field(p, 'mainText')
                : field(p, 'secondaryText'),
            placeId: field(p, 'placeId'),
          ),
    ];
  }

  Future<Coordinates?> details(String placeId) async {
    final data = await _call('getPlaceDetails', {'placeId': placeId});
    return switch ((data?['lat'], data?['lng'])) {
      (final num lat, final num lng) => Coordinates(
        lat.toDouble(),
        lng.toDouble(),
      ),
      _ => null,
    };
  }
}
