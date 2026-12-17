import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/utils/command.dart';

/// Promociones enviadas y el detalle de una, para el admin.
class AdminPromotionsViewModel extends ChangeNotifier {
  AdminPromotionsViewModel({required PromotionsRepository promotions})
    : _promotions = promotions {
    delete = Command1<void, Promotion>(_promotions.delete)
      ..addListener(notifyListeners);
    listen();
  }

  final PromotionsRepository _promotions;
  DateTime get now => DateTime.now();

  late final Command1<void, Promotion> delete;

  StreamSubscription<List<Promotion>>? _sub;
  List<Promotion>? _list;
  bool _failed = false;

  /// `null` mientras carga.
  List<Promotion>? get promotions => _list;
  bool get failed => _failed;

  void listen() {
    _sub?.cancel();
    _failed = false;
    _sub = _promotions.watch().listen(
      (list) {
        _list = list;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) {
        _failed = true;
        notifyListeners();
        ErrorReporter.report(e, st, reason: 'admin_promotions');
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
