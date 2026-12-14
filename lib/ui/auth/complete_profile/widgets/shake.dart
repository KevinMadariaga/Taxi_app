import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Sacude horizontalmente a [child] cada vez que cambia [trigger]
/// mientras [active] (el campo tiene error): marca qué falta al tocar
/// "Crear mi cuenta".
class Shake extends StatefulWidget {
  const Shake({
    super.key,
    required this.active,
    required this.trigger,
    required this.child,
  });

  final bool active;
  final int trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.active &&
        widget.trigger != old.trigger &&
        !MediaQuery.of(context).disableAnimations) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final dx = math.sin(_ctrl.value * math.pi * 4) * 8 * (1 - _ctrl.value);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
