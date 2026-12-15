import 'package:flutter/material.dart';

import 'package:taxi_app/core/theme/app_palette.dart';

/// Fila de ETA/distancia — dos variantes (expandida: texto largo con
/// separador; colapsada: chips con ícono), promovida tal cual desde
/// `UserTripInfoCard`/`DriverClientInfoCard` (pixel-idénticas en ambas
/// tarjetas hoy).
class EtaDistanciaRow extends StatelessWidget {
  const EtaDistanciaRow({
    super.key,
    required this.etaText,
    required this.distanceText,
    required this.expanded,
    this.showLabel = true,
  });

  final String etaText;
  final String distanceText;
  final bool expanded;

  /// `false`: variante expandida sin la etiqueta "Tiempo estimado" —
  /// métrica de una sola línea tipo "1 min · 374 m" (tarjeta del
  /// conductor). `true` (default): mantiene el texto largo original para
  /// no afectar a `trip_info_card.dart` (lado cliente).
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    if (expanded) {
      final texto = showLabel
          ? 'Tiempo estimado: $etaText • $distanceText'
          : '$etaText · $distanceText';
      return Text(
        texto,
        style: showLabel
            ? TextStyle(color: context.palette.ink500, fontSize: 12)
            : TextStyle(
                color: context.palette.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.schedule_rounded, size: 16, color: context.palette.ink500),
        const SizedBox(width: 4),
        Text(
          etaText,
          style: TextStyle(
            color: context.palette.ink700,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 16),
        Icon(Icons.route_outlined, size: 16, color: context.palette.ink500),
        const SizedBox(width: 4),
        Text(
          distanceText,
          style: TextStyle(
            color: context.palette.ink700,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
