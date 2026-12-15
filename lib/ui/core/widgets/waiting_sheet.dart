import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Hoja de la espera en el punto de recogida, la misma para el cliente y el
/// conductor: cuánto queda y el botón para seguir.
class WaitingSheet extends StatelessWidget {
  const WaitingSheet({
    super.key,
    required this.title,
    required this.message,
    required this.action,
    required this.onAction,
    this.secondsLeft,
    this.loading = false,
    this.error,
    this.onMoreTime,
    this.moreTime = 'Dar 3 minutos más',
    this.moreTimeLoading = false,
    this.chat,
  });

  final String title;
  final String message;
  final String action;

  /// `null` = bloqueado.
  final VoidCallback? onAction;

  /// `null` = ya no hay cuenta atrás.
  final int? secondsLeft;
  final bool loading;

  /// La hoja tapa los avisos de la pantalla: el error va aquí.
  final String? error;

  /// `null` = no se puede dar más tiempo.
  final VoidCallback? onMoreTime;
  final String moreTime;
  final bool moreTimeLoading;

  /// Entrada al chat: la hoja tapa el de la pantalla.
  final Widget? chat;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.grey300,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: palette.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              if (secondsLeft != null) ...[
                Text(
                  _format(secondsLeft!),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    color: palette.infoText,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: palette.textSecondary),
              ),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.errorText,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (chat != null) ...[chat!, const SizedBox(height: 10)],
              if (onMoreTime != null) ...[
                AppButton(
                  label: moreTime,
                  icon: Icons.more_time_rounded,
                  secondary: true,
                  height: 48,
                  loading: moreTimeLoading,
                  onPressed: loading ? null : onMoreTime,
                ),
                const SizedBox(height: 10),
              ],
              AppButton(label: action, loading: loading, onPressed: onAction),
            ],
          ),
        ),
      ),
    );
  }

  static String _format(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(safe ~/ 60)}:${two(safe % 60)}';
  }
}

/// Abre y cierra la hoja de la espera en la pantalla del viaje. No se puede
/// descartar a mano: manda el estado del viaje.
mixin WaitingSheetHost<T extends StatefulWidget> on State<T> {
  bool _shown = false;
  Route<void>? _route;

  /// Llamar con cada cambio. La hoja se redibuja con [listenable].
  void syncWaitingSheet({
    required bool visible,
    required Listenable listenable,
    required WidgetBuilder builder,
  }) {
    if (visible == _shown) return;
    if (!visible) return closeWaitingSheet();
    _shown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_shown || _route != null) return;
      final route = ModalBottomSheetRoute<void>(
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        backgroundColor: Colors.transparent,
        // `isDismissible` no detiene el botón atrás de Android.
        builder: (_) => PopScope(
          canPop: false,
          child: ListenableBuilder(
            listenable: listenable,
            builder: (context, _) => builder(context),
          ),
        ),
      );
      _route = route;
      // Si venía del chat, el teclado tapaba los botones.
      FocusManager.instance.primaryFocus?.unfocus();
      Navigator.of(context, rootNavigator: true).push(route);
    });
  }

  void closeWaitingSheet() {
    final route = _route;
    _shown = false;
    _route = null;
    if (!mounted || route == null || !route.isActive) return;
    final navigator = Navigator.of(context, rootNavigator: true);
    // Con el chat encima, un `pop` cerraba el chat y dejaba esta hoja puesta
    // para siempre.
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }
}
