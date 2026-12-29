import 'dart:typed_data';

import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/admin_content/admin_content.dart';
import 'package:taxi_app/data/services/ads/ads_firestore_service.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'ads_repository.dart';

class AdsRepositoryFirebase implements AdsRepository {
  AdsRepositoryFirebase({required AdsFirestoreService service})
    : _service = service;

  final AdsFirestoreService _service;

  Future<Result<void>> _run(
    String action,
    Future<void> Function() write,
  ) async {
    try {
      await write();
      return const Result.ok(null);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'anuncios: $action');
      return Result.error(AppException(adminActionError(e, action: action)));
    }
  }

  @override
  Stream<List<Ad>> watch() => _service.watch();

  @override
  Future<Result<void>> create(
    Uint8List image,
    AdText text, {
    int? days,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) => _run(
    'guardar',
    () => _service.create(
      image,
      text,
      days: days,
      testers: testers,
      audience: audience,
    ),
  );

  @override
  Future<Result<void>> update(
    Ad ad,
    AdText text, {
    int? days,
    Uint8List? newImage,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) => _run(
    'guardar',
    () => _service.update(
      ad,
      text,
      days: days,
      newImage: newImage,
      testers: testers,
      audience: audience,
    ),
  );

  @override
  Future<Result<void>> delete(Ad ad) =>
      _run('eliminar', () => _service.delete(ad));
}
