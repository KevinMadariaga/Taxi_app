import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/repositories/ads/ads_repository.dart';
import 'package:taxi_app/data/repositories/external_apps/external_apps_repository.dart';
import 'package:taxi_app/domain/models/ad.dart';
import 'package:taxi_app/domain/models/promotion.dart';

/// Anuncios del carrusel del inicio del cliente.
class AdsCarouselViewModel extends ChangeNotifier {
  AdsCarouselViewModel({
    required AdsRepository ads,
    required ExternalAppsRepository externalApps,
    this.audience = PromotionAudience.clients,
  }) : _externalApps = externalApps {
    _sub = ads.watch().listen(
      (list) {
        _all = list;
        notifyListeners();
      },
      // Sin anuncios no pasa nada: el carrusel no ocupa espacio.
      onError: (Object e, StackTrace st) =>
          ErrorReporter.report(e, st, reason: 'carrusel de anuncios'),
    );
  }

  /// Quién mira el carrusel.
  final PromotionAudience audience;
  final ExternalAppsRepository _externalApps;
  StreamSubscription<List<Ad>>? _sub;
  List<Ad> _all = const [];

  /// Los vigentes ahora: uno que vence deja de salir en la siguiente vuelta.
  List<Ad> get active {
    final now = DateTime.now();
    return [
      for (final ad in _all)
        if (ad.forMe && ad.isFor(audience) && ad.isActive(now)) ad,
    ];
  }

  /// WhatsApp o Instagram del negocio. `false` si no se pudo abrir.
  Future<bool> open(Uri? link) async =>
      link != null && await _externalApps.openLink(link);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
