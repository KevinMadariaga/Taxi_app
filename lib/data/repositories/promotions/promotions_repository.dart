import 'package:flutter/foundation.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/result.dart';

/// Promociones del admin: enviarlas, corregirlas y cuáles mostrar en el
/// inicio.
abstract class PromotionsRepository {
  /// Más nueva primero: el historial (50) o las recientes del inicio.
  Stream<List<Promotion>> watch({int limit = 50});

  /// `null` si ya no existe o no se pudo leer.
  Future<Promotion?> get(String id);

  /// Llega por notificación a [audience] y sale una vez en su inicio. Con
  /// [testers] es una prueba que solo les llega a ellos. [imageUrl]: una ya
  /// subida.
  Future<Result<void>> send({
    required String title,
    required String body,
    required PromotionAudience audience,
    required int days,
    Uint8List? image,
    String imageUrl = '',
    List<String> testers = const [],
  });

  /// Solo notificación, sin ventana en el inicio: a [audience] o, si es `null`,
  /// a los de [userIds]. Devuelve a cuántos de [userIds] les llegó.
  Future<Result<int?>> sendMessage({
    required String title,
    required String body,
    required PromotionAudience? audience,
    List<String> userIds = const [],
  });

  /// No vuelve a notificar. [days] `null` deja la vigencia como estaba.
  Future<Result<void>> update(
    Promotion promo, {
    required String title,
    required String body,
    required PromotionAudience audience,
    int? days,
    Uint8List? newImage,
    bool removeImage = false,
    List<String> testers = const [],
  });

  Future<Result<void>> delete(Promotion promo);

  /// Quita una prueba que ya se envió a todos, sin borrar su imagen.
  Future<Result<void>> deleteTest(Promotion promo);

  /// Las que ya salieron en este teléfono.
  Future<Set<String>> seenIds();
  Future<void> markSeen(String id);

  /// Id de la que el usuario pidió ver tocando su notificación o la campana;
  /// `null` si no hay pedido.
  ValueListenable<String?> get requests;

  /// La pedida, y la da por atendida. `forced`: desde la campana, sale aunque
  /// ya se haya visto.
  ({String id, bool forced})? takeRequest();
}
