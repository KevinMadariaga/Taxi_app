import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/client_ratings.dart';

/// "★ 4.8 (12)": promedio que los conductores le han dado al cliente, o
/// "Nuevo". Mientras carga no ocupa espacio.
class ClientRatingBadge extends StatelessWidget {
  const ClientRatingBadge({
    super.key,
    required this.clientId,
    this.fontSize = 12,
  });

  final String clientId;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final ratings = context.watch<ClientRatings?>();
    final rating = ratings?.of(clientId);
    if (ratings == null || !ratings.isLoaded(clientId)) {
      return const SizedBox.shrink();
    }
    final palette = context.palette;
    if (rating == null) {
      return Text(
        'Nuevo',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
        ),
      );
    }
    final average = rating.average.toStringAsFixed(1);
    return Semantics(
      label:
          'Calificación del cliente $average de 5, ${rating.count} '
          'calificaciones',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.star_rounded,
            size: fontSize + 3,
            color: AppColores.primary,
          ),
          const SizedBox(width: 2),
          Text(
            average,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: palette.textPrimary,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            '(${rating.count})',
            style: TextStyle(fontSize: fontSize, color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}
