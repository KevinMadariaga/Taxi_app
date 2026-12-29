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

  /// Cada punto del GPS mientras la app está abierta. No pide el permiso: sin
  /// él no emite nada.
  Stream<Coordinates> watchPosition();

  /// Como [currentPosition], pero para el conductor: además revisa si el
  /// teléfono está simulando la ubicación.
  Future<Coordinates?> currentDriverPosition();

  /// La última que ya conoce el teléfono, al instante y sin encender el GPS.
  /// `null` si no hay, es vieja o está simulada.
  Future<Coordinates?> recentDriverPosition();

  /// Permiso "siempre", necesario para compartir la posición en un viaje.
  Future<bool> hasBackgroundPermission();

  Future<bool> requestBackgroundPermission();

  /// Ajustes de la app, para cambiar un permiso a mano.
  Future<void> openAppSettings();

  /// Pide (solo Android) que el ahorro de batería no corte el rastreo.
  Future<void> requestUnrestrictedBattery();

  /// Última ubicación guardada en el teléfono, para mostrar algo al instante.
  Future<Coordinates?> lastKnownPosition();

  Future<void> rememberPosition(Coordinates position);

  /// Dirección legible; sin red o sin resultado, un texto genérico.
  Future<String> addressFor(Coordinates position);
}
