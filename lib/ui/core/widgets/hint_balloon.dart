import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Globo negro con la punta arriba a la izquierda, hacia lo que explica
/// (la dirección de recogida, la tarjeta del conductor).
class HintBalloon extends StatelessWidget {
  const HintBalloon({
    super.key,
    required this.message,
    required this.onClose,
    this.onTap,
  });

  final String message;
  final VoidCallback onClose;

  /// Tocar el texto (p. ej. ir a configurarlo).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // En oscuro el relleno casi no se distingue del fondo: lo marca el borde.
    final colors = controlColors(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Material(
        color: colors.primary,
        elevation: 6,
        shape: _BalloonBorder(BorderSide(color: colors.primaryBorder)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                  child: Text(
                    message,
                    style: const TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Cerrar',
              onPressed: onClose,
              color: Colors.white,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              icon: const Icon(Icons.close_rounded, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rectángulo de radio 16 con una punta arriba a la izquierda.
class _BalloonBorder extends OutlinedBorder {
  const _BalloonBorder(BorderSide side) : super(side: side);

  static const _tip = Size(16, 8);
  static const _tipLeft = 24.0;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path.combine(
    PathOperation.union,
    Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16))),
    Path()
      ..moveTo(rect.left + _tipLeft, rect.top + 1)
      ..relativeLineTo(_tip.width / 2, -_tip.height - 1)
      ..relativeLineTo(_tip.width / 2, _tip.height + 1)
      ..close(),
  );

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(getOuterPath(rect), side.toPaint());

  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      _BalloonBorder(side ?? this.side);

  @override
  ShapeBorder scale(double t) => _BalloonBorder(side.scale(t));
}
