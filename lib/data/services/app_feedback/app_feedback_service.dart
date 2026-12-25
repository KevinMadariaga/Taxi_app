import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// "¿Qué opinas de Ride?": cuántos viajes lleva quien usa el teléfono y el
/// envío de su opinión.
class AppFeedbackService {
  AppFeedbackService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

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

  /// En `sugerencias`, donde la lee el administrador.
  Future<void> send({
    required String userId,
    required bool asDriver,
    required int stars,
    required String message,
  }) async {
    // Con `await`: devolver el futuro de `add` (que trae un documento) hacía
    // fallar el `timeout` de quien llama.
    await _db.collection('sugerencias').add({
      'userId': userId,
      'tipo': asDriver ? 'conductor' : 'cliente',
      'mensaje': message,
      'estrellas': stars,
      'creadoEn': FieldValue.serverTimestamp(),
      'visto': false,
    });
  }
}
