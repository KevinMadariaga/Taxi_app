import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Pantalla de un viaje en curso, la misma para el cliente y el conductor: el
/// mapa de fondo, [status] arriba y [sheet] con las acciones abajo.
class TripLayout extends StatefulWidget {
  const TripLayout({
    super.key,
    required this.map,
    required this.status,
    required this.sheet,
    required this.emergency,
  });

  /// Recibe lo que tapan la tarjeta de arriba y la hoja: el mapa centra y pone
  /// sus botones en lo que queda a la vista.
  final Widget Function(BuildContext context, EdgeInsets covered) map;
  final Widget status;
  final Widget sheet;
  final Widget emergency;

  @override
  State<TripLayout> createState() => _TripLayoutState();
}

class _TripLayoutState extends State<TripLayout> {
  static const _maxWidth = 560.0;

  double _statusHeight = 0;
  double _sheetHeight = 0;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final screen = MediaQuery.sizeOf(context);
    final safe = MediaQuery.viewPaddingOf(context);
    final statusTop = safe.top + 8;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // El mapa llega hasta arriba.
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: widget.map(
              context,
              EdgeInsets.only(
                top: statusTop + _statusHeight,
                bottom: _sheetHeight,
              ),
            ),
          ),
          Positioned(
            top: statusTop,
            left: 12,
            right: 12,
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxWidth),
                child: _MeasureHeight(
                  onChange: (height) => setState(() => _statusHeight = height),
                  child: widget.status,
                ),
              ),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 12 + _sheetHeight,
            child: widget.emergency,
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _MeasureHeight(
              onChange: (height) => setState(() => _sheetHeight = height),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 20,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: palette.grey400,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: _maxWidth,
                          // Con letra muy grande desliza, sin tapar el mapa.
                          maxHeight: screen.height * 0.55,
                        ),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            14,
                            20,
                            16 + safe.bottom,
                          ),
                          child: widget.sheet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Cuánto falta: tiempo en grande, distancia y avance del tramo. Con [message]
/// ya no hay camino que medir (el conductor llegó) y sale el aviso.
class TripStatusCard extends StatelessWidget {
  const TripStatusCard({
    super.key,
    required this.title,
    this.eta,
    this.distance,
    this.progress = 0,
    this.message,
  });

  final String title;

  /// `null` mientras se calcula la ruta.
  final String? eta;
  final String? distance;
  final double progress;
  final String? message;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final message = this.message;
    final distance = this.distance;
    final secondary = TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: palette.textSecondary,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.borderSubtle),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: message != null
            ? [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(message, style: secondary),
              ]
            : [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: secondary,
                ),
                const SizedBox(height: 4),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        eta ?? 'Calculando…',
                        style: TextStyle(
                          fontSize: 26,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    if (distance != null) Text(distance, style: secondary),
                  ],
                ),
                const SizedBox(height: 10),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: progress.clamp(0.0, 1.0)),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOut,
                  builder: (context, value, _) => LinearProgressIndicator(
                    // Un mínimo a la vista: vacía parece que no carga.
                    value: 0.04 + value * 0.96,
                    minHeight: 6,
                    borderRadius: BorderRadius.circular(3),
                    color: AppColores.primary,
                    backgroundColor: palette.grey300,
                    semanticsLabel: 'Avance del recorrido',
                  ),
                ),
              ],
      ),
    );
  }
}

/// Avisa el alto de [child] cada vez que cambia.
class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onChange, required super.child});

  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) => renderObject.onChange = onChange;
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onChange);

  ValueChanged<double> onChange;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (height == _last) return;
    _last = height;
    // Durante el layout no se puede reconstruir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onChange(height);
    });
  }
}
