/// Abrir otras apps del teléfono.
abstract class ExternalAppsRepository {
  /// Abre un chat de WhatsApp con [message] escrito. `false` si no se pudo.
  Future<bool> openWhatsApp({required String phone, required String message});
}
