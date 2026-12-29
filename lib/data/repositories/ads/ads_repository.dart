import 'dart:typed_data';

import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/result.dart';

/// Anuncios del carrusel del inicio del cliente.
abstract class AdsRepository {
  /// Más nuevo primero; el admin ve también los vencidos para borrarlos.
  Stream<List<Ad>> watch();

  /// [image] ya recortada. [days] `null`: sin vencimiento.
  /// Con [testers] es una prueba que solo ven ellos.
  Future<Result<void>> create(
    Uint8List image,
    AdText text, {
    int? days,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  });

  /// [days] `null` deja el vencimiento como estaba, `0` lo quita.
  /// [newImage] reemplaza la actual.
  Future<Result<void>> update(
    Ad ad,
    AdText text, {
    int? days,
    Uint8List? newImage,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  });

  Future<Result<void>> delete(Ad ad);
}
