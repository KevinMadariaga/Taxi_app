import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/domain/models/penalty.dart';

/// "Incluye $1.100 por penalización", para un viaje ya ajustado; `null` si no
/// tiene ajuste. [adjustment] es negativo si quien debe es el conductor.
String? penaltyNote(double adjustment) {
  if (adjustment == 0) return null;
  final amount = '\$${formatCurrency(adjustment.abs())}';
  return adjustment > 0
      ? 'Incluye $amount por penalización'
      : 'Incluye un descuento de $amount por penalización';
}

/// Aviso antes de pedir o aceptar: este viaje va a cobrar la penalización.
class PenaltyNotice extends StatelessWidget {
  const PenaltyNotice({super.key, required this.fare, required this.forDriver});

  final num fare;
  final bool forDriver;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final amount = penaltyFor(fare);
    if (amount == 0) return const SizedBox.shrink();
    final value = '\$${formatCurrency(amount)}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 20, color: palette.errorText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              forDriver
                  ? 'Cancelaste un viaje en curso: en este cobras '
                        '$penaltyPercent % menos ($value).'
                  : 'Cancelaste un viaje en curso: este cuesta '
                        '$penaltyPercent % más ($value).',
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
