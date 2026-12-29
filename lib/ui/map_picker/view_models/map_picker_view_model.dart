import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/location/location_repository.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// Punto confirmado en el mapa. `address` puede venir vacía si se confirmó
/// antes de resolverla: quien la recibe la completa.
typedef MapPick = ({Coordinates position, String address});

/// "Elige en el mapa": el pin queda fijo en el centro y se mueve el mapa;
/// al quedarse quieto se busca la dirección del punto.
class MapPickerViewModel extends ChangeNotifier {
  MapPickerViewModel({
    required LocationRepository location,
    required Coordinates initial,
    String? initialAddress,
  }) : _location = location,
       _center = initial {
    final address = initialAddress?.trim() ?? '';
    if (address.isNotEmpty) {
      _address = address;
      _cache[_keyOf(initial)] = address;
      _lastResolved = initial;
    } else {
      unawaited(_resolve(initial));
    }
  }

  final LocationRepository _location;

  /// Menos que esto (~5 m) no vale otra consulta de dirección.
  static const _minMove = 0.00005;

  /// Espera a que el mapa se quede quieto antes de buscar la dirección.
  static const idleDelay = Duration(milliseconds: 180);

  final _cache = <String, String>{};
  Coordinates _center;
  Coordinates? _lastResolved;
  String _address = '';
  bool _resolving = false;
  int _token = 0;
  Timer? _idle;
  bool _disposed = false;

  Coordinates get center => _center;
  String get address => _address;
  bool get isResolving => _resolving;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Mientras se arrastra: solo guarda el centro (sin redibujar).
  void onCameraMove(Coordinates target) => _center = target;

  void onCameraIdle() {
    _idle?.cancel();
    _idle = Timer(idleDelay, () {
      final last = _lastResolved;
      if (last != null && !_movedEnough(last, _center)) return;
      unawaited(_resolve(_center));
    });
  }

  MapPick confirm() {
    final resolved = _lastResolved;
    // Aún buscando, o el mapa ya se movió: la que hay es de otro punto.
    final stale =
        _resolving || resolved == null || _movedEnough(resolved, _center);
    return (position: _center, address: stale ? '' : _address);
  }

  static String _keyOf(Coordinates c) =>
      '${c.latitude.toStringAsFixed(5)},${c.longitude.toStringAsFixed(5)}';

  static bool _movedEnough(Coordinates a, Coordinates b) =>
      (a.latitude - b.latitude).abs() > _minMove ||
      (a.longitude - b.longitude).abs() > _minMove;

  Future<void> _resolve(Coordinates point) async {
    _lastResolved = point;
    final cached = _cache[_keyOf(point)];
    if (cached != null) {
      _address = cached;
      _resolving = false;
      _notify();
      return;
    }
    final token = ++_token;
    _resolving = true;
    _notify();
    String address;
    try {
      address = await _location.addressFor(point);
    } catch (_) {
      // Sin red o punto sin dirección: se confirma igual, con texto vacío.
      address = '';
    }
    // Llegó tarde: el mapa ya se movió a otro punto.
    if (token != _token || _disposed) return;
    if (address.isNotEmpty) _cache[_keyOf(point)] = address;
    _address = address;
    _resolving = false;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _idle?.cancel();
    super.dispose();
  }
}
