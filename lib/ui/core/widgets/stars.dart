import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Calificación en cinco estrellas, con medias. Solo para mostrar.
class Stars extends StatelessWidget {
  const Stars({super.key, required this.value, this.size = 16});

  final double value;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${value.toStringAsFixed(1)} de 5 estrellas',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            value >= i
                ? Icons.star_rounded
                : value >= i - 0.5
                ? Icons.star_half_rounded
                : Icons.star_outline_rounded,
            size: size,
            color: value >= i - 0.5
                ? AppColores.primary
                : context.palette.grey600,
          ),
      ],
    ),
  );
}
