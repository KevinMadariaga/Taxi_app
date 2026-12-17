import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/promotion.dart';

import '../promotion_listener_view_model.dart';
import 'promotion_popup.dart';

/// Invisible, en el inicio de cliente y conductor. Abre la ventana de una
/// promoción al tocar su notificación (o la campana) y, sola, la más nueva
/// que toque. Cada una se ve una vez. Espera a que el inicio termine lo suyo
/// ([enabled]: bienvenida, recorrido, permisos) y a que no haya un viaje u
/// otra pantalla encima.
class PromotionListener extends StatefulWidget {
  const PromotionListener({
    super.key,
    required this.audience,
    required this.enabled,
  });

  final PromotionAudience audience;
  final ValueListenable<bool> enabled;

  @override
  State<PromotionListener> createState() => _PromotionListenerState();
}

class _PromotionListenerState extends State<PromotionListener> {
  late final _vm = PromotionListenerViewModel(
    promotions: context.read(),
    audience: widget.audience,
  );
  late final AppLifecycleListener _lifecycle;
  bool _showing = false;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _vm.addListener(_try);
    widget.enabled.addListener(_try);
    _lifecycle = AppLifecycleListener(onResume: _try);
    // Tocada con la app cerrada: el pedido llegó antes que este inicio.
    WidgetsBinding.instance.addPostFrameCallback((_) => _try());
  }

  @override
  void dispose() {
    _vm.removeListener(_try);
    widget.enabled.removeListener(_try);
    _wait?.cancel();
    _lifecycle.dispose();
    _vm.dispose();
    super.dispose();
  }

  /// Espera un instante (deja terminar lo que se esté cerrando, como la
  /// lista de la campana) y revisa si hay algo que mostrar.
  void _try() {
    if (_showing || !mounted || !widget.enabled.value) return;
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 350), _showIfDue);
  }

  Future<void> _showIfDue() async {
    if (_showing || !mounted || !widget.enabled.value) return;
    _showing = true;
    try {
      if (ModalRoute.of(context)?.isCurrent != true) return;
      final (:promo, :missing) = await _vm.next();
      if (!mounted) return;
      if (missing) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Esta promoción ya no está disponible.'),
          ),
        );
      }
      if (promo != null) await showPromotionPopup(context, promo);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'PromotionListener');
    } finally {
      _showing = false;
      // Un toque que llegó mientras había otra ventana abierta.
      if (mounted && _vm.hasRequest) _try();
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
