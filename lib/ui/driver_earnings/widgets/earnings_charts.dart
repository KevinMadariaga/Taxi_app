import 'dart:math';

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/driver_earnings/view_models/driver_earnings_view_model.dart';

/// De lunes a domingo, como `DateTime.weekday`.
const weekdays = [
  'Lunes',
  'Martes',
  'Miércoles',
  'Jueves',
  'Viernes',
  'Sábado',
  'Domingo',
];

typedef ChartBar = ({
  String label,
  String? detail,
  int trips,
  VoidCallback onTap,
});

/// Viajes por día o por semana, una barra cada uno.
class BarsChart extends StatelessWidget {
  const BarsChart({super.key, required this.bars});

  final List<ChartBar> bars;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final most = bars.fold(1, (most, bar) => max(most, bar.trips));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final bar in bars)
          Expanded(
            child: Semantics(
              button: true,
              label: '${bar.label} ${bar.detail ?? ''}, ${bar.trips} viajes',
              excludeSemantics: true,
              child: InkWell(
                onTap: bar.onTap,
                borderRadius: BorderRadius.circular(8),
                child: Column(
                  children: [
                    // Alto completo para que toda la columna se pueda tocar.
                    SizedBox(
                      height: 140,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        spacing: 4,
                        children: [
                          if (bar.trips > 0)
                            _text(
                              '${bar.trips}',
                              palette.textSecondary,
                              FontWeight.w700,
                            ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 26,
                            height: 6 + 94 * bar.trips / most,
                            decoration: BoxDecoration(
                              color: bar.trips > 0
                                  ? AppColores.primary
                                  : palette.grey300,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    _text(bar.label, palette.textSecondary, FontWeight.w500),
                    if (bar.detail case final detail?)
                      _text(detail, palette.textPrimary, FontWeight.w700),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  static Widget _text(String text, Color color, FontWeight weight) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      style: TextStyle(fontSize: 12, fontWeight: weight, color: color),
    ),
  );
}

/// El día por franjas; la que más dejó, resaltada.
class ShiftsChart extends StatelessWidget {
  const ShiftsChart({super.key, required this.shifts, required this.bestHour});

  final Map<Shift, Earnings> shifts;

  /// `null` = no ganó nada ese día.
  final int? bestHour;

  static const _icons = {
    Shift.morning: Icons.wb_sunny_rounded,
    Shift.afternoon: Icons.light_mode_rounded,
    Shift.night: Icons.nightlight_round,
    Shift.dawn: Icons.bedtime_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final best = bestHour;
    if (best == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Sin actividad este día',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textSecondary),
        ),
      );
    }
    final most = shifts.values.map((e) => e.earned).reduce(max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: palette.brandChipBackground,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Mejor hora: $best:00 – ${(best + 1) % 24}:00',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: palette.brandChipText,
            ),
          ),
        ),
        for (final row in const [
          [Shift.morning, Shift.afternoon],
          [Shift.night, Shift.dawn],
        ])
          Row(
            spacing: 10,
            children: [
              for (final shift in row)
                Expanded(child: _shift(palette, shift, shifts[shift]!, most)),
            ],
          ),
      ],
    );
  }

  static Widget _shift(
    AppPalette palette,
    Shift shift,
    Earnings earnings,
    double most,
  ) {
    final top = earnings.earned == most;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: top
            ? AppColores.primary.withValues(alpha: 0.10)
            : palette.grey100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: top ? AppColores.primary : palette.borderSubtle,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 4,
            children: [
              Icon(_icons[shift], color: AppColores.primary, size: 16),
              Expanded(
                child: Text(
                  shift.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          Text(
            '${shift.start}h – ${shift.end % 24}h',
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
          ),
          Text(
            earnings.trips == 1 ? '1 viaje' : '${earnings.trips} viajes',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '\$${formatCurrency(earnings.earned)}',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: earnings.earned > 0
                    ? palette.successText
                    : palette.textSecondary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: earnings.earned / most,
              backgroundColor: palette.grey300,
              color: AppColores.primary,
              minHeight: 5,
            ),
          ),
        ],
      ),
    );
  }
}
