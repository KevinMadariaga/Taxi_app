import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Globo negro con la punta hacia lo que explica: arriba a la izquierda (la
/// dirección de recogida, la tarjeta del conductor) o, con [towardsLastTab],
/// abajo, hacia la última de las cuatro pestañas del inicio.
class HintBalloon extends StatelessWidget {
  const HintBalloon({
    super.key,
    required this.message,
    required this.onClose,
    this.onTap,
    this.towardsLastTab = false,
  });

  final String message;
  final VoidCallback onClose;

  /// Tocar el texto (p. ej. ir a configurarlo).
  final VoidCallback? onTap;
  final bool towardsLastTab;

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
        shape: _BalloonBorder(
          BorderSide(color: colors.primaryBorder),
          towardsLastTab: towardsLastTab,
        ),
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

/// Rectángulo de radio 16 con una punta.
class _BalloonBorder extends OutlinedBorder {
  const _BalloonBorder(BorderSide side, {required this.towardsLastTab})
    : super(side: side);

  final bool towardsLastTab;

  static const _tip = Size(16, 8);
  static const _tipLeft = 24.0;

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path.combine(
    PathOperation.union,
    Path()..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16))),
    towardsLastTab ? _tipDown(rect) : _tipUp(rect),
  );

  static Path _tipUp(Rect rect) => Path()
    ..moveTo(rect.left + _tipLeft, rect.top + 1)
    ..relativeLineTo(_tip.width / 2, -_tip.height - 1)
    ..relativeLineTo(_tip.width / 2, _tip.height + 1)
    ..close();

  // El centro de la última de cuatro partes iguales.
  static Path _tipDown(Rect rect) => Path()
    ..moveTo(rect.right - rect.width / 8 - _tip.width / 2, rect.bottom - 1)
    ..relativeLineTo(_tip.width / 2, _tip.height + 1)
    ..relativeLineTo(_tip.width / 2, -_tip.height - 1)
    ..close();

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) =>
      canvas.drawPath(getOuterPath(rect), side.toPaint());

  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      _BalloonBorder(side ?? this.side, towardsLastTab: towardsLastTab);

  @override
  ShapeBorder scale(double t) =>
      _BalloonBorder(side.scale(t), towardsLastTab: towardsLastTab);
}
