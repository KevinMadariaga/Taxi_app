/// Datos de la app instalada.
abstract class AppInfoRepository {
  /// Versión instalada (`1.0.13`); `null` si no se pudo leer.
  Future<String?> version();
}
