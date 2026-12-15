import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';

/// Onda de "buscando" alrededor del conductor: sale al montarse y otra vez
/// cada [interval]. Entre una y otra no pinta nada.
///
/// Si al cumplirse el tiempo el inicio no está a la vista ([isVisible], otra
/// pantalla encima), esa vuelta se pierde. En segundo plano la cuenta se
/// detiene y empieza de cero al volver.
class SonarWave extends StatefulWidget {
  const SonarWave({super.key, required this.isVisible});

  static const interval = Duration(minutes: 5);
  static const duration = Duration(milliseconds: 4200);

  final bool isVisible;

  @override
  State<SonarWave> createState() => _SonarWaveState();
}

class _SonarWaveState extends State<SonarWave>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: SonarWave.duration,
  );
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () {
        _timer?.cancel();
        _controller.reset();
      },
      onShow: _schedule,
    );
    _schedule();
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
  }

  @override
  void didUpdateWidget(SonarWave oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isVisible) _controller.reset();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(SonarWave.interval, (_) => _play());
  }

  void _play() {
    if (!mounted || !widget.isVisible) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    // Movimiento reducido en los ajustes del teléfono.
    if (MediaQuery.disableAnimationsOf(context)) return;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        size: const Size.square(240),
        painter: _WavePainter(_controller),
      ),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  static const _rings = 3;

  /// Parte de la animación que dura cada anillo; salen escalonados.
  static const _span = 0.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (!progress.isAnimating) return;
    final center = size.center(Offset.zero);
    for (var i = 0; i < _rings; i++) {
      final start = i * (1 - _span) / (_rings - 1);
      final t = (progress.value - start) / _span;
      if (t <= 0 || t >= 1) continue;
      final radius = 24 + (size.width / 2 - 24) * Curves.easeOut.transform(t);
      // Aparece y se desvanece, sin cortes.
      final opacity = math.sin(math.pi * math.sqrt(t));
      canvas
        ..drawCircle(
          center,
          radius,
          Paint()..color = AppColores.primary.withValues(alpha: 0.22 * opacity),
        )
        ..drawCircle(
          center,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = AppColores.primary.withValues(alpha: 0.8 * opacity),
        );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
