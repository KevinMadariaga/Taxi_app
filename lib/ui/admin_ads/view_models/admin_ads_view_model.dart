import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/utils/command.dart';

/// Anuncios publicados, para el admin.
class AdminAdsViewModel extends ChangeNotifier {
  AdminAdsViewModel({required AdsRepository ads}) : _ads = ads {
    delete = Command1<void, Ad>(_ads.delete)..addListener(notifyListeners);
    listen();
  }

  final AdsRepository _ads;
  DateTime get now => DateTime.now();

  late final Command1<void, Ad> delete;

  StreamSubscription<List<Ad>>? _sub;
  List<Ad>? _list;
  bool _failed = false;

  /// `null` mientras carga.
  List<Ad>? get ads => _list;
  bool get failed => _failed;

  void listen() {
    _sub?.cancel();
    _failed = false;
    _sub = _ads.watch().listen(
      (list) {
        _list = list;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) {
        _failed = true;
        notifyListeners();
        ErrorReporter.report(e, st, reason: 'admin_ads');
      },
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _sub?.cancel();
    delete.removeListener(notifyListeners);
    super.dispose();
  }
}
