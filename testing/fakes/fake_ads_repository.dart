import 'dart:async';
import 'dart:typed_data';

import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/app_exception.dart';
import 'package:taxi_app/utils/result.dart';

/// [AdsRepository] en memoria.
class FakeAdsRepository implements AdsRepository {
  FakeAdsRepository({List<Ad> ads = const []}) : _ads = List.of(ads);

  final List<Ad> _ads;
  final _changes = StreamController<List<Ad>>.broadcast();

  /// `true` = nada se puede guardar.
  bool fail = false;
  final created = <({AdText text, int? days})>[];
  final updated = <({String id, AdText text, int? days, bool newImage})>[];
  final deleted = <String>[];

  /// Los usuarios de prueba de cada [create] y de cada [update].
  final audiences = <PromotionAudience>[];
  final createdFor = <List<String>>[];
  final updatedFor = <List<String>>[];

  static const _error = AppException('No se pudo guardar.');

  void emit(List<Ad> ads) {
    _ads
      ..clear()
      ..addAll(ads);
    _changes.add(List.of(_ads));
  }

  @override
  Stream<List<Ad>> watch() async* {
    yield List.of(_ads);
    yield* _changes.stream;
  }

  @override
  Future<Result<void>> create(
    Uint8List image,
    AdText text, {
    int? days,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) async {
    if (fail) return const Result.error(_error);
    createdFor.add(testers);
    audiences.add(audience);
    created.add((text: text, days: days));
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> update(
    Ad ad,
    AdText text, {
    int? days,
    Uint8List? newImage,
    List<String> testers = const [],
    PromotionAudience audience = PromotionAudience.clients,
  }) async {
    if (fail) return const Result.error(_error);
    updatedFor.add(testers);
    audiences.add(audience);
    updated.add((
      id: ad.id,
      text: text,
      days: days,
      newImage: newImage != null,
    ));
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> delete(Ad ad) async {
    if (fail) return const Result.error(_error);
    deleted.add(ad.id);
    emit(_ads.where((a) => a.id != ad.id).toList());
    return const Result.ok(null);
  }
}
