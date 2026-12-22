import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/ui/app_update/view_models/app_update_view_model.dart';

import 'mandatory_update_screen.dart';
import 'update_available_dialog.dart';

/// Envuelve la app y avisa si salió una versión nueva al volver de segundo
/// plano. Al arrancar lo revisa el splash.
class AppUpdateGate extends StatefulWidget {
  const AppUpdateGate({
    super.key,
    required this.navigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  @override
  State<AppUpdateGate> createState() => _AppUpdateGateState();
}

class _AppUpdateGateState extends State<AppUpdateGate> {
  late final _vm = AppUpdateViewModel(updates: context.read());
  late final AppLifecycleListener _lifecycle;
  bool _busy = false;

  /// `resumed` llega también tras un `inactive` corto (cerrar un permiso,
  /// bajar la cortina): solo cuenta si antes hubo `paused`. Si no, el aviso
  /// salía dos veces en la primera apertura, con el del splash.
  bool _wasPaused = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onPause: () => _wasPaused = true,
      onResume: () {
        if (!_wasPaused) return;
        _wasPaused = false;
        _check();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_busy || MandatoryUpdateScreen.isOpen) return;
    _busy = true;
    try {
      final update = await _vm.onResumed();
      if (update == null || !mounted) return;
      if (update.isMandatory) {
        showMandatoryUpdate(update, onUpdate: () => _vm.openStore(update));
        return;
      }
      final ctx = widget.navigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      if (await showUpdateDialog(ctx, update)) {
        await _vm.openStore(update);
      }
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
