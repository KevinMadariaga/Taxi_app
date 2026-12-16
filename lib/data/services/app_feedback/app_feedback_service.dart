import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/services/sugerencias_service.dart';

/// "¿Qué opinas de Ride?": cuántos viajes lleva quien usa el teléfono y el
/// envío de su opinión.
class AppFeedbackService {
  /// Suma un viaje y devuelve cuántos van.
  Future<int> countTrip({required bool asDriver}) async {
    final prefs = await SharedPreferences.getInstance();
    final key = asDriver
        ? 'sugerencia_viajes_conductor'
        : 'sugerencia_viajes_cliente';
    final count = (prefs.getInt(key) ?? 0) + 1;
    await prefs.setInt(key, count);
    return count;
  }

  // ponytail: delega en core porque lo comparte el panel admin; se trae aquí
  // al migrarlo.
  Future<void> send({
    required String userId,
    required bool asDriver,
    required int stars,
    required String message,
  }) => SugerenciasService.instance.enviar(
    userId: userId,
    tipo: asDriver ? 'conductor' : 'cliente',
    mensaje: message,
    estrellas: stars,
  );
}
