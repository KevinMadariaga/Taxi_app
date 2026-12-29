import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/promotions/promotions_repository.dart';
import 'package:taxi_app/domain/models/promotion.dart';

/// Qué promoción toca mostrar en el inicio de cliente y conductor: la que el
/// usuario pidió tocando su notificación o la campana, o la más reciente
/// para [audience] que siga vigente y no haya salido en este teléfono.
class PromotionListenerViewModel extends ChangeNotifier {
  PromotionListenerViewModel({
    required PromotionsRepository promotions,
    required this.audience,
  }) : _promotions = promotions {
    _promotions.requests.addListener(notifyListeners);
    // Las últimas; con margen porque las pruebas de otros ocupan puesto.
    _sub = _promotions.watch(limit: 20).listen(
      (list) {
        _recent = list;
        notifyListeners();
      },
      onError: (Object e, StackTrace st) =>
          ErrorReporter.report(e, st, reason: 'promociones del inicio'),
    );
  }

  final PromotionsRepository _promotions;
  final PromotionAudience audience;
  StreamSubscription<List<Promotion>>? _sub;
  List<Promotion> _recent = const [];

  /// Hay un pedido del usuario esperando.
  bool get hasRequest => _promotions.requests.value != null;

  /// La siguiente, y queda vista. `missing`: la pedida ya no existe.
  Future<({Promotion? promo, bool missing})> next() async {
    final request = _promotions.takeRequest();
    Promotion? promo;
    var missing = false;
    if (request != null) {
      // Desde la notificación, una que ya salió (sola en el inicio o por un
      // toque anterior) no se repite; desde la campana, sí.
      if (request.forced ||
          !(await _promotions.seenIds()).contains(request.id)) {
        promo = await _promotions.get(request.id);
        missing = promo == null;
      }
    } else {
      promo = promotionToShow(
        _recent,
        audience: audience,
        seen: await _promotions.seenIds(),
        now: DateTime.now(),
      );
    }
    if (promo != null) await _promotions.markSeen(promo.id);
    return (promo: promo, missing: missing);
  }

  @override
  void dispose() {
    _promotions.requests.removeListener(notifyListeners);
    _sub?.cancel();
    super.dispose();
  }
}
