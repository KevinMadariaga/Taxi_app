import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/admin_content/admin_content.dart';
import 'package:taxi_app/data/services/promotions/promotions_firestore_service.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

import 'promotions_repository.dart';

class PromotionsRepositoryFirebase implements PromotionsRepository {
  PromotionsRepositoryFirebase({required PromotionsFirestoreService service})
    : _service = service;

  final PromotionsFirestoreService _service;

  Future<Result<T>> _run<T>(String action, Future<T> Function() write) async {
    try {
      return Result.ok(await write());
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'promociones: $action');
      return Result.error(AppException(adminActionError(e, action: action)));
    }
  }

  @override
  Stream<List<Promotion>> watch({int limit = 50}) =>
      _service.watch(limit: limit);

  @override
  Future<Promotion?> get(String id) async {
    try {
      return await _service.get(id);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'promociones: leer');
      return null;
    }
  }

  @override
  Future<Result<void>> send({
    required String title,
    required String body,
    required PromotionAudience audience,
    required int days,
    Uint8List? image,
    String imageUrl = '',
    List<String> testers = const [],
  }) => _run(
    'enviar',
    () => _service.send(
      title: title,
      body: body,
      audience: audience,
      days: days,
      image: image,
      imageUrl: imageUrl,
      testers: testers,
    ),
  );

  @override
  Future<Result<int?>> sendMessage({
    required String title,
    required String body,
    required PromotionAudience? audience,
    List<String> userIds = const [],
  }) => _run(
    'enviar',
    () => _service.sendMessage(
      title: title,
      body: body,
      audience: audience,
      userIds: userIds,
    ),
  );

  @override
  Future<Result<void>> update(
    Promotion promo, {
    required String title,
    required String body,
    required PromotionAudience audience,
    int? days,
    Uint8List? newImage,
    bool removeImage = false,
    List<String> testers = const [],
  }) => _run(
    'guardar',
    () => _service.update(
      promo,
      title: title,
      body: body,
      audience: audience,
      days: days,
      newImage: newImage,
      removeImage: removeImage,
      testers: testers,
    ),
  );

  @override
  Future<Result<void>> delete(Promotion promo) =>
      _run('eliminar', () => _service.delete(promo));

  @override
  Future<Result<void>> deleteTest(Promotion promo) =>
      _run('eliminar', () => _service.deleteTest(promo));

  @override
  Future<Set<String>> seenIds() async {
    try {
      return await _service.seenIds();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'promociones: vistas');
      return const {};
    }
  }

  @override
  Future<void> markSeen(String id) async {
    try {
      await _service.markSeen(id);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'promociones: marcar vista');
    }
  }

  @override
  ValueListenable<String?> get requests => _service.requested;

  @override
  ({String id, bool forced})? takeRequest() => _service.takeRequest();
}
