import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/helpers/permisos_helper.dart';
import 'package:taxi_app/core/services/tracking_service.dart';
import 'package:taxi_app/core/services/ubicacion_servicio.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// GPS, geocodificación inversa y última ubicación guardada en el teléfono.
class DeviceLocationService {
  DeviceLocationService({UbicacionService? gps})
    : _gps = gps ?? UbicacionService();

  // Claves de siempre: cambiarlas haría perder la última ubicación al
  // actualizar la app.
  static const _latKey = 'cli_last_lat';
  static const _lngKey = 'cli_last_lng';

  // ponytail: el GPS y el permiso siguen en `UbicacionService` (legacy, lo
  // usan otras pantallas); se mueve aquí cuando se migren.
  final UbicacionService _gps;

  Future<bool> isServiceEnabled() =>
      PermissionsHelper.isLocationServiceEnabled();

  Future<bool> hasPermission() => PermissionsHelper.hasLocationPermission();

  Future<bool> requestPermission() =>
      PermissionsHelper.requestLocationPermission();

  /// Abre los ajustes de ubicación del sistema.
  Future<void> openSettings() => Geolocator.openLocationSettings();

  /// `null` si no hay permiso o el GPS no responde en 15 s: bajo techo
  /// `getCurrentPosition` puede no terminar nunca y el inicio queda tapado
  /// por "Obteniendo ubicación...".
  Future<Coordinates?> currentPosition() async {
    final p = await _gps.obtenerUbicacionActual().timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
    return p == null ? null : Coordinates(p.latitude, p.longitude);
  }

  // ponytail: `TrackingService` (legacy) revisa además el GPS simulado; se
  // mueve aquí al migrar el viaje del conductor.
  Future<Coordinates?> currentDriverPosition() async {
    final p = await TrackingService().obtenerUbicacionActual().timeout(
      const Duration(seconds: 15),
      onTimeout: () => null,
    );
    return p == null ? null : Coordinates(p.latitude, p.longitude);
  }

  /// Más vieja que esto, el conductor ya puede estar en otro lado.
  static const Duration _recent = Duration(minutes: 5);

  Future<Coordinates?> recentDriverPosition() async {
    final p = await Geolocator.getLastKnownPosition();
    if (p == null || p.isMocked) return null;
    if (DateTime.now().difference(p.timestamp) > _recent) return null;
    return Coordinates(p.latitude, p.longitude);
  }

  Future<bool> hasBackgroundPermission() =>
      PermissionsHelper.hasBackgroundLocationPermission();

  Future<bool> requestBackgroundPermission() =>
      PermissionsHelper.requestBackgroundLocationPermission();

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<void> requestUnrestrictedBattery() =>
      PermissionsHelper.requestIgnoreBatteryOptimizations();

  Future<Coordinates?> readLastKnown() async {
    final prefs = await SharedPreferences.getInstance();
    final lat = prefs.getDouble(_latKey);
    final lng = prefs.getDouble(_lngKey);
    return lat == null || lng == null ? null : Coordinates(lat, lng);
  }

  Future<void> saveLastKnown(Coordinates position) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_latKey, position.latitude);
    await prefs.setDouble(_lngKey, position.longitude);
  }

  /// Dirección corta ("lugar, calle"). Recorre todos los resultados porque
  /// el primero a veces es solo un Plus Code; si ninguno sirve, devuelve
  /// [textoSinDireccion]. Lanza si falla la geocodificación.
  Future<String> addressFor(Coordinates position) async {
    final placemarks = await placemarkFromCoordinates(
      position.latitude,
      position.longitude,
    );
    String clean(String? s) {
      final t = s?.trim() ?? '';
      return esPlusCode(t) ? '' : t;
    }

    for (final p in placemarks) {
      final parts = [
        clean(p.name),
        clean(p.street),
        p.subLocality?.trim() ?? '',
        p.locality?.trim() ?? '',
      ].where((s) => s.isNotEmpty).toList();
      if (parts.isNotEmpty) return parts.take(2).join(', ');
    }
    return textoSinDireccion;
  }
}
