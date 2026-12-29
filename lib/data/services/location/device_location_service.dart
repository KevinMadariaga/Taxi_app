import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/utils/direccion_format.dart';
import 'package:taxi_app/data/services/location/mock_location_detector.dart';
import 'package:taxi_app/data/services/permissions/permissions_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

/// GPS, geocodificación inversa y última ubicación guardada en el teléfono.
class DeviceLocationService {
  // Claves de siempre: cambiarlas haría perder la última ubicación al
  // actualizar la app.
  static const _latKey = 'cli_last_lat';
  static const _lngKey = 'cli_last_lng';

  Future<bool> isServiceEnabled() =>
      PermissionsService.isLocationServiceEnabled();

  Future<bool> hasPermission() => PermissionsService.hasLocationPermission();

  Future<bool> requestPermission() =>
      PermissionsService.requestLocationPermission();

  /// Abre los ajustes de ubicación del sistema.
  Future<void> openSettings() => Geolocator.openLocationSettings();

  static const Duration _maxWait = Duration(seconds: 15);

  /// Una lectura del GPS, pidiendo el permiso si falta. `null` si no hay
  /// permiso o el GPS no responde en 15 s: bajo techo `getCurrentPosition`
  /// puede no terminar nunca.
  Future<Position?> readPosition() async {
    if (!await requestPermission()) return null;
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: _maxWait,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// El tope cuenta también la pregunta del permiso: si no, el inicio queda
  /// tapado por "Obteniendo ubicación...".
  Future<Coordinates?> currentPosition() async {
    final p = await readPosition().timeout(_maxWait, onTimeout: () => null);
    return p == null ? null : Coordinates(p.latitude, p.longitude);
  }

  /// Igual, y avisa a Crashlytics si la ubicación es falsa.
  Future<Coordinates?> currentDriverPosition() async {
    final p = await readPosition().timeout(_maxWait, onTimeout: () => null);
    if (p == null) return null;
    MockLocationDetector.instance.check(p, origin: 'lectura puntual');
    return Coordinates(p.latitude, p.longitude);
  }

  /// Con menos precisión que esta, el punto puede caer en otra calle.
  static const double _maxAccuracyMeters = 50;

  /// Solo con la app abierta: no enciende el GPS en segundo plano.
  Stream<Coordinates> watchPosition() =>
      Geolocator.getPositionStream(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              distanceFilter: 15,
            ),
          )
          .where((p) => p.accuracy <= _maxAccuracyMeters)
          .map((p) => Coordinates(p.latitude, p.longitude));

  /// Más vieja que esto, el conductor ya puede estar en otro lado.
  static const Duration _recent = Duration(minutes: 5);

  Future<Coordinates?> recentDriverPosition() async {
    final p = await Geolocator.getLastKnownPosition();
    if (p == null || p.isMocked) return null;
    if (DateTime.now().difference(p.timestamp) > _recent) return null;
    return Coordinates(p.latitude, p.longitude);
  }

  Future<bool> hasBackgroundPermission() =>
      PermissionsService.hasBackgroundLocationPermission();

  Future<bool> requestBackgroundPermission() =>
      PermissionsService.requestBackgroundLocationPermission();

  Future<void> openAppSettings() => Geolocator.openAppSettings();

  Future<void> requestUnrestrictedBattery() =>
      PermissionsService.requestIgnoreBatteryOptimizations();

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
        // Android repite la calle como nombre: "Calle 7, Calle 7".
      ].where((s) => s.isNotEmpty).toSet();
      if (parts.isNotEmpty) return parts.take(2).join(', ');
    }
    return textoSinDireccion;
  }
}
