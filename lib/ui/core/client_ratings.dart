import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/client_rating/client_rating_repository.dart';
import 'package:taxi_app/domain/models/client_rating.dart';

/// Promedios de clientes ya leídos en esta sesión. Los comparten la solicitud
/// entrante, el viaje y la cuenta: cada cliente se lee una sola vez, también
/// si falló (reintentar en cada build sería una lectura por frame).
class ClientRatings extends ChangeNotifier {
  ClientRatings(this._repository);

  final ClientRatingRepository _repository;
  final _cache = <String, ClientRating?>{};
  final _loading = <String>{};
  bool _disposed = false;

  bool isLoaded(String clientId) => _cache.containsKey(clientId);

  /// Promedio de [clientId]. Si aún no se ha leído lo pide, devuelve `null` y
  /// avisa cuando llegue.
  ClientRating? of(String clientId) {
    if (clientId.isNotEmpty && !isLoaded(clientId) && _loading.add(clientId)) {
      // Fuera del build que lo pidió: notificar durante un build lanza.
      scheduleMicrotask(() => _load(clientId));
    }
    return _cache[clientId];
  }

  Future<void> _load(String clientId) async {
    _cache[clientId] = await _repository.get(clientId);
    _loading.remove(clientId);
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
