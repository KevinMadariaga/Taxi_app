import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Cinco estrellas para calificar y, debajo, lo que significa la elegida.
class StarRating extends StatelessWidget {
  const StarRating({super.key, required this.stars, required this.onChanged});

  /// 0 = sin elegir.
  final int stars;
  final ValueChanged<int> onChanged;

  static const _labels = ['Muy malo', 'Malo', 'Regular', 'Bueno', 'Excelente'];

  @override
  Widget build(BuildContext context) {
    final empty = controlColors(context).border;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 300),
          child: Row(
            children: [
              for (var value = 1; value <= 5; value++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: stars == value,
                    label: '$value de 5 estrellas, ${_labels[value - 1]}',
                    excludeSemantics: true,
                    onTap: () => onChanged(value),
                    child: InkResponse(
                      key: ValueKey('star-$value'),
                      onTap: () => onChanged(value),
                      child: SizedBox(
                        height: 56,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Icon(
                            value <= stars
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            size: 54,
                            color: value <= stars ? AppColores.primary : empty,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (stars > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              _labels[stars - 1],
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: context.palette.textPrimary,
              ),
            ),
          ),
      ],
    );
  }
}
