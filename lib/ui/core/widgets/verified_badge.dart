import 'package:flutter/material.dart';

/// Insignia azul de identidad validada, junto al nombre.
class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key, this.size = 22});

  /// El azul que la gente ya reconoce como "cuenta verificada"; igual en claro
  /// y en oscuro.
  static const Color color = Color(0xFF0095F6);

  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Identidad validada',
    child: Stack(
      alignment: Alignment.center,
      children: [
        // El chulo del ícono es un hueco: sin esto, en oscuro se vería negro.
        Container(
          width: size * 0.6,
          height: size * 0.6,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
        ),
        Icon(Icons.verified_rounded, size: size, color: color),
      ],
    ),
  );
}
