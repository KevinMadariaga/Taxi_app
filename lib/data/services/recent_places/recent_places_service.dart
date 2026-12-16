import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/domain/models/recent_place.dart';

/// Últimos destinos, guardados en el teléfono y separados por cuenta.
class RecentPlacesService {
  static const _maxEntries = 6;

  // Clave de siempre: cambiarla borraría el historial al actualizar la app.
  static String _key(String? uid) => 'historial_destinos_${uid ?? 'anon'}';

  /// Más recientes primero.
  Future<List<RecentPlace>> getAll(String? uid) async {
    final prefs = await SharedPreferences.getInstance();
    return [
      for (final raw in prefs.getStringList(_key(uid)) ?? const <String>[])
        ?_decode(raw),
    ];
  }

  /// Lo pone primero; si ya estaba (misma posición) no se duplica.
  Future<void> add(String? uid, RecentPlace place) async {
    final places = [
      place,
      for (final old in await getAll(uid))
        if (!_samePosition(old.position, place.position)) old,
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key(uid),
      places.take(_maxEntries).map(_encode).toList(),
    );
  }

  static bool _samePosition(Coordinates a, Coordinates b) {
    const epsilon = 0.0001; // ~11 m
    return (a.latitude - b.latitude).abs() < epsilon &&
        (a.longitude - b.longitude).abs() < epsilon;
  }

  static String _encode(RecentPlace place) => jsonEncode({
    'nombre': place.name,
    'direccion': place.address,
    'lat': place.position.latitude,
    'lng': place.position.longitude,
  });

  /// `null` si la entrada está dañada.
  static RecentPlace? _decode(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final name = map['nombre'] as String? ?? '';
      final address = map['direccion'] as String? ?? '';
      return RecentPlace(
        name: name.isEmpty ? address : name,
        address: address,
        position: Coordinates(
          (map['lat'] as num).toDouble(),
          (map['lng'] as num).toDouble(),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}
