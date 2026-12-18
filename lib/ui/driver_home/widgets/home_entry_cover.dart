import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';

/// Tapa el inicio mientras llegan el perfil, la posición y las solicitudes, y
/// se desvanece una sola vez con todo ya en su sitio.
class HomeEntryCover extends StatefulWidget {
  const HomeEntryCover({
    super.key,
    required this.isReady,
    this.failed = false,
    required this.onRetry,
  });

  final bool isReady;

  /// No llegó el perfil: en vez de cargar para siempre, se ofrece reintentar.
  final bool failed;
  final VoidCallback onRetry;

  @override
  State<HomeEntryCover> createState() => _HomeEntryCoverState();
}

class _HomeEntryCoverState extends State<HomeEntryCover> {
  late bool _gone = widget.isReady;

  @override
  Widget build(BuildContext context) {
    if (_gone) return const SizedBox.shrink();
    return AnimatedOpacity(
      opacity: widget.isReady ? 0 : 1,
      duration: const Duration(milliseconds: 700),
      // La primera mitad sigue tapado: la hoja toma su alto y el mapa se
      // encuadra sin que se vea.
      curve: const Interval(0.5, 1, curve: Curves.easeOut),
      onEnd: () => setState(() => _gone = true),
      child: BlockSemantics(
        child: ColoredBox(
          color: context.palette.background,
          child: Center(
            child: widget.failed
                ? LoadError(
                    title: 'No se pudo cargar tu perfil',
                    loading: false,
                    onRetry: widget.onRetry,
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox.square(
                        dimension: 32,
                        child: CircularProgressIndicator(strokeWidth: 3),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Preparando tu inicio...',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
