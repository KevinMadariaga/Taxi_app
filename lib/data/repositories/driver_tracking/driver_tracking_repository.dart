import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/result.dart';

/// Posición del conductor durante un viaje: la ve el cliente en su mapa.
abstract class DriverTrackingRepository {
  /// Cada pantalla abre el suyo: si compartieran uno, al cerrarse la anterior
  /// apagaría el GPS de la nueva.
  TripTracking open({required String driverId, required String tripId});
}

abstract class TripTracking {
  /// El GPS está enviando puntos.
  bool get active;

  /// Envía un punto ya y sigue con cada movimiento. Con [background], también
  /// con la pantalla apagada o con otra app delante. Si ya está enviando no
  /// cambia nada: para pasar de un modo a otro, antes [stop].
  Future<Result<void>> start({bool background = true});

  /// Un solo punto, sin esperar al próximo movimiento. Nunca falla.
  Future<void> sendCurrent();

  /// Deja de enviar, aunque [start] no haya terminado de arrancar.
  Future<void> stop();

  /// Escribe [position] sin pasar por el GPS: simula recorridos en pruebas.
  Future<void> sendSimulated(Coordinates position);
}
