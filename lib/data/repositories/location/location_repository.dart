import 'package:taxi_app/domain/models/coordinates.dart';

/// Ubicación del teléfono. Ningún método falla: sin dato devuelve `null` o
/// el texto genérico, porque la pantalla siempre puede seguir sin él.
abstract class LocationRepository {
  /// El GPS del teléfono está encendido.
  Future<bool> isServiceEnabled();

  Future<bool> hasPermission();

  /// Muestra el diálogo del sistema. `true` si quedó concedido.
  Future<bool> requestPermission();

  /// Abre los ajustes de ubicación del sistema.
  Future<void> openSettings();

  /// Pide permiso si hace falta. `null` sin permiso o sin respuesta del GPS.
  Future<Coordinates?> currentPosition();

  /// Última ubicación guardada en el teléfono, para mostrar algo al instante.
  Future<Coordinates?> lastKnownPosition();

  Future<void> rememberPosition(Coordinates position);

  /// Dirección legible; sin red o sin resultado, un texto genérico.
  Future<String> addressFor(Coordinates position);
}
