import 'package:taxi_app/domain/models/coordinates.dart';
import 'package:taxi_app/utils/result.dart';

/// Posición del conductor durante un viaje: la ve el cliente en su mapa.
abstract class DriverTrackingRepository {
  /// Cada pantalla abre el suyo: si compartieran uno, al cerrarse la anterior
  /// apagaría el GPS de la nueva.
  TripTracking open({required String tripId});
}

abstract class TripTracking {
  /// El GPS está enviando puntos.
  bool get active;

  /// Cada punto del GPS, para el mapa del propio conductor: a la base solo
  /// llega uno cada tanto.
  Stream<Coordinates> get positions;

  /// Envía un punto ya y sigue escuchando el GPS, también con la pantalla
  /// apagada: uno cada 30 s hacia la recogida y, con [onBoard], cada 60 s hacia
  /// el destino. Si ya está encendido solo cambia el ritmo.
  Future<Result<void>> start({bool onBoard = false});

  /// Un solo punto, sin esperar al próximo movimiento. Nunca falla.
  Future<void> sendCurrent();

  /// Deja de enviar, aunque [start] no haya terminado de arrancar.
  Future<void> stop();

  /// Escribe [position] sin pasar por el GPS: simula recorridos en pruebas.
  Future<void> sendSimulated(Coordinates position);
}
