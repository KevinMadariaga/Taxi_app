import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/route_info.dart';

/// Última ruta calculada de cada viaje, en el teléfono.
///
/// Las claves `trip_cache_*` son las de siempre: el cierre de sesión las borra
/// por ese prefijo.
class TripRouteCacheService {
  static const _routeKey = 'trip_cache_route_';

  /// Las escribían versiones anteriores; aquí solo se limpian.
  static const _oldKeys = [
    'trip_cache_solicitud_',
    'trip_cache_messages_',
    'trip_cache_pending_locations_',
    'route_cache_',
  ];

  Future<void> write(String tripId, RouteInfo route) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      '$_routeKey$tripId',
      jsonEncode({
        'distanceMeters': route.distanceKm * 1000,
        'points': [
          for (final p in route.points) {'lat': p.latitude, 'lng': p.longitude},
        ],
      }),
    );
  }

  /// `null` si no hay o no sirve para dibujar un camino.
  Future<RouteInfo?> read(String tripId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_routeKey$tripId');
    if (raw == null || raw.isEmpty) return null;
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final points = [
      for (final p in (map['points'] as List? ?? const []).whereType<Map>())
        Coordinates((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()),
    ];
    if (points.length < 2) return null;
    return RouteInfo(
      points: points,
      distanceKm: ((map['distanceMeters'] as num?)?.toDouble() ?? 0) / 1000,
    );
  }

  Future<void> clear(String tripId) async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in [_routeKey, ..._oldKeys]) {
      await prefs.remove('$key$tripId');
    }
  }
}
