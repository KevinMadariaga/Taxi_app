import 'package:taxi_app/core/constants/solicitud_estado.dart';

import 'coordinates.dart';
import 'trip.dart';

/// Viaje sin terminar, tal como lo ve el administrador en su mapa.
class LiveTrip {
  const LiveTrip(this.trip, {this.requestedAt, this.offerCount = 0});

  final Trip trip;
  final DateTime? requestedAt;

  /// Contraofertas de conductores que el cliente no ha respondido.
  final int offerCount;

  bool get isSearching => trip.status == SolicitudEstado.buscando;

  /// Dónde está el conductor; mientras busca, dónde espera el cliente.
  Coordinates? get position => isSearching
      ? trip.client.position
      : trip.driver.position ?? trip.client.position;

  /// Desde aquí se avisa que nadie lo ha aceptado.
  static const longSearch = Duration(minutes: 3);

  Duration searchingFor(DateTime now) {
    final since = requestedAt;
    if (!isSearching || since == null || since.isAfter(now)) {
      return Duration.zero;
    }
    return now.difference(since);
  }

  bool isWaitingTooLong(DateTime now) => searchingFor(now) >= longSearch;
}
