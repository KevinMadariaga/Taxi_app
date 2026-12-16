import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:taxi_app/domain/models/coordinates.dart';

/// Ruta por calles: Google Directions y, si falla, el servidor de OSRM.
///
/// La key de Google vive solo en el servidor (`getDirectionsRoute`,
/// `functions/index.js`).
class RouteService {
  static final _functions = FirebaseFunctions.instance;
  static const _osrmUrl = 'https://router.project-osrm.org';

  // La última ruta se reutiliza unos segundos: el rastreo la pide en cada
  // punto del GPS aunque casi no se haya movido.
  static const _reuseFor = Duration(seconds: 8);
  ({String key, List<Coordinates> points, DateTime at})? _last;

  /// Si ninguno responde, la línea recta entre los dos puntos.
  Future<List<Coordinates>> roadPoints(Coordinates from, Coordinates to) async {
    final key = '${_rounded(from)}|${_rounded(to)}';
    final now = DateTime.now();
    if (_last case final last?
        when last.key == key && now.difference(last.at) < _reuseFor) {
      return last.points;
    }
    for (final source in [_fromGoogle, _fromOsrm]) {
      try {
        final points = await source(from, to);
        if (points.isEmpty) continue;
        _last = (key: key, points: points, at: now);
        return points;
      } catch (e) {
        debugPrint('[RouteService] sin ruta: $e');
      }
    }
    return [from, to];
  }

  static String _rounded(Coordinates p) =>
      '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}';

  static Future<List<Coordinates>> _fromGoogle(
    Coordinates from,
    Coordinates to,
  ) async {
    final result = await _functions
        .httpsCallable('getDirectionsRoute')
        .call<Object?>({
          'originLat': from.latitude,
          'originLng': from.longitude,
          'destLat': to.latitude,
          'destLng': to.longitude,
        })
        .timeout(const Duration(seconds: 6));
    final encoded = (result.data as Map?)?['encodedPolyline'] as String?;
    return decodePolyline(encoded ?? '');
  }

  static Future<List<Coordinates>> _fromOsrm(
    Coordinates from,
    Coordinates to,
  ) async {
    final response = await http
        .get(
          Uri.parse(
            '$_osrmUrl/route/v1/driving/'
            '${from.longitude},${from.latitude};${to.longitude},${to.latitude}'
            '?overview=full&geometries=geojson',
          ),
        )
        .timeout(const Duration(seconds: 6));
    if (response.statusCode != 200) return const [];
    final body = json.decode(response.body) as Map<String, dynamic>;
    final route = (body['routes'] as List?)?.firstOrNull as Map?;
    final points = (route?['geometry'] as Map?)?['coordinates'] as List?;
    return [
      // GeoJSON trae la longitud primero.
      for (final p in points ?? const <dynamic>[])
        if (p case [final num lng, final num lat, ...])
          Coordinates(lat.toDouble(), lng.toDouble()),
    ];
  }

  /// Formato "encoded polyline" de Google.
  @visibleForTesting
  static List<Coordinates> decodePolyline(String encoded) {
    final points = <Coordinates>[];
    var index = 0, lat = 0, lng = 0;

    int next() {
      var shift = 0, result = 0, byte = 0;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20);
      return (result & 1) != 0 ? ~(result >> 1) : result >> 1;
    }

    while (index < encoded.length) {
      lat += next();
      lng += next();
      points.add(Coordinates(lat / 1e5, lng / 1e5));
    }
    return points;
  }
}
