import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [PromotionsRepository] en memoria.
class FakePromotionsRepository implements PromotionsRepository {
  FakePromotionsRepository({List<Promotion> promotions = const []})
    : _promotions = List.of(promotions);

  final List<Promotion> _promotions;
  final _changes = StreamController<List<Promotion>>.broadcast();

  bool fail = false;
  final seen = <String>{};
  final sent = <({String title, PromotionAudience audience, int days})>[];
  final updated = <({String id, String title, int? days, bool removeImage})>[];
  final deleted = <String>[];
  final deletedTests = <String>[];
  final sentFor = <List<String>>[];
  final sentImageUrls = <String>[];
  final updatedFor = <List<String>>[];

  static const _error = AppException('No se pudo enviar.');

  void emit(List<Promotion> promotions) {
    _promotions
      ..clear()
      ..addAll(promotions);
    _changes.add(List.of(_promotions));
  }

  @override
  Stream<List<Promotion>> watch({int limit = 50}) async* {
    yield _promotions.take(limit).toList();
    yield* _changes.stream.map((l) => l.take(limit).toList());
  }

  @override
  Future<Promotion?> get(String id) async =>
      _promotions.where((p) => p.id == id).firstOrNull;

  @override
  Future<Result<void>> send({
    required String title,
    required String body,
    required PromotionAudience audience,
    required int days,
    Uint8List? image,
    String imageUrl = '',
    List<String> testers = const [],
  }) async {
    if (fail) return const Result.error(_error);
    sent.add((title: title, audience: audience, days: days));
    sentFor.add(testers);
    sentImageUrls.add(imageUrl);
    return const Result.ok(null);
  }

  final messages =
      <({String title, PromotionAudience? audience, List<String> userIds})>[];

  /// A cuántos les llegó el siguiente mensaje.
  int? reached;

  @override
  Future<Result<int?>> sendMessage({
    required String title,
    required String body,
    required PromotionAudience? audience,
    List<String> userIds = const [],
  }) async {
    if (fail) return const Result.error(_error);
    messages.add((title: title, audience: audience, userIds: userIds));
    return Result.ok(reached);
  }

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
  }) async {
    if (fail) return const Result.error(_error);
    updatedFor.add(testers);
    updated.add((
      id: promo.id,
      title: title,
      days: days,
      removeImage: removeImage,
    ));
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> delete(Promotion promo) async {
    if (fail) return const Result.error(_error);
    deleted.add(promo.id);
    emit(_promotions.where((p) => p.id != promo.id).toList());
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> deleteTest(Promotion promo) async {
    if (fail) return const Result.error(_error);
    deletedTests.add(promo.id);
    return const Result.ok(null);
  }

  @override
  Future<Set<String>> seenIds() async => Set.of(seen);

  @override
  Future<void> markSeen(String id) async => seen.add(id);

  /// La que "tocó" el usuario.
  final requested = ValueNotifier<String?>(null);
  bool _forced = false;

  void request(String id, {bool forced = false}) {
    _forced = forced;
    requested.value = id;
  }

  @override
  ValueListenable<String?> get requests => requested;

  @override
  ({String id, bool forced})? takeRequest() {
    final id = requested.value;
    if (id == null) return null;
    requested.value = null;
    return (id: id, forced: _forced);
  }
}
