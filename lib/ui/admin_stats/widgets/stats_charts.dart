import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'package:taxi_app/domain/models/day_stats.dart';

/// Colores de los resultados de una solicitud. Paleta validada (claro y
/// oscuro: contraste, croma y separación para daltonismo) en el orden en
/// que se apilan, que es el que mantiene separados los pares parecidos
/// (rojo y ámbar nunca quedan juntos). Siempre van con su etiqueta.
abstract final class OutcomeColors {
  static const completed = Color(0xFF1F6FD1);
  static const unanswered = Color(0xFFB86E00);
  static const inProgress = Color(0xFF0E9488);
  static const cancelled = Color(0xFFD93A3A);

  static const legend = [
    ('Completadas', completed),
    ('Sin respuesta', unanswered),
    ('En curso', inProgress),
    ('Canceladas', cancelled),
  ];
}

/// Tope "redondo" del eje (1, 2, 5 × 10ⁿ) para que las líneas guía caigan
/// en números fáciles de leer.
int roundAxisTop(int max) {
  if (max <= 4) return 4;
  final p = math.pow(10, (math.log(max) / math.ln10).floor()).toInt();
  for (final m in [1, 2, 5, 10]) {
    if (m * p >= max) return m * p;
  }
  return 10 * p;
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.items});

  final List<(String, Color)> items;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final (text, color) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.palette.textSecondary,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// Eje Y con líneas guía recesivas y la etiqueta de every una, y el área de
/// las bars encima. Compartido por las dos gráficas.
class _ChartFrame extends StatelessWidget {
  const _ChartFrame({
    required this.top,
    required this.bars,
    required this.xLabels,
  });

  final int top;
  final Widget bars;
  final Widget xLabels;

  static const double height = 170;
  static const double axisWidth = 30;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final axisStyle = TextStyle(fontSize: 11, color: palette.textSecondary);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: axisWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('$top', style: axisStyle),
                    Text('${top ~/ 2}', style: axisStyle),
                    Text('0', style: axisStyle),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Stack(
                  children: [
                    for (final f in [0.0, 0.5, 1.0])
                      Positioned(
                        left: 0,
                        right: 0,
                        top: (height - 1) * f,
                        child: Container(
                          height: 1,
                          color: palette.borderSubtle.withValues(
                            alpha: f == 1.0 ? 1 : 0.6,
                          ),
                        ),
                      ),
                    Positioned.fill(child: bars),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.only(left: axisWidth + 6),
          child: xLabels,
        ),
      ],
    );
  }
}

/// Etiquetas del eje X sin chocar: muestra una de every [every].
class _XLabels extends StatelessWidget {
  const _XLabels({required this.labels, required this.every});

  final List<String> labels;
  final int every;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 11, color: context.palette.textSecondary);
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Text(
              i % every == 0 || i == labels.length - 1 ? labels[i] : '',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.visible,
              softWrap: false,
              style: style,
            ),
          ),
      ],
    );
  }
}

/// Barras apiladas por día con el resultado de las solicitudes creadas
/// ese día. Tocar una barra elige el día ([onSelect]).
class OutcomesByDayChart extends StatelessWidget {
  const OutcomesByDayChart({
    super.key,
    required this.days,
    required this.selected,
    required this.onSelect,
  });

  final List<DayStats> days;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final top = roundAxisTop(days.fold(0, (m, d) => math.max(m, d.created)));
    return _ChartFrame(
      top: top,
      bars: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: _DayColumn(
                day: days[i],
                top: top,
                isSelected: i == selected,
                onTap: () => onSelect(i),
              ),
            ),
        ],
      ),
      xLabels: _XLabels(
        labels: [for (final d in days) '${d.day.day}'],
        every: (days.length / 8).ceil(),
      ),
    );
  }
}

class _DayColumn extends StatelessWidget {
  const _DayColumn({
    required this.day,
    required this.top,
    required this.isSelected,
    required this.onTap,
  });

  final DayStats day;
  final int top;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // De abajo hacia arriba, en el orden de la leyenda.
    final segments = [
      (day.completed, OutcomeColors.completed),
      (day.unanswered, OutcomeColors.unanswered),
      (day.inProgress, OutcomeColors.inProgress),
      (day.cancelled, OutcomeColors.cancelled),
    ].where((s) => s.$1 > 0).toList();
    return Semantics(
      button: true,
      selected: isSelected,
      label:
          '${day.day.day}/${day.day.month}: ${day.created} creadas, '
          '${day.completed} completadas, ${day.cancelled} canceladas',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(
            color: isSelected
                ? acentoMarca(context).withValues(alpha: 0.10)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: LayoutBuilder(
            builder: (context, c) {
              final width = math.min(c.maxWidth * 0.62, 26.0);
              return Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  for (var k = segments.length - 1; k >= 0; k--) ...[
                    Container(
                      width: width,
                      // Los separadores de 2 px salen del height disponible:
                      // la suma nunca pasa del área de la gráfica.
                      height:
                          (c.maxHeight - 2 * (segments.length - 1)) *
                          segments[k].$1 /
                          top,
                      decoration: BoxDecoration(
                        color: segments[k].$2,
                        borderRadius: k == segments.length - 1
                            ? const BorderRadius.vertical(
                                top: Radius.circular(4),
                              )
                            : null,
                      ),
                    ),
                    if (k > 0) SizedBox(height: 2, width: width),
                  ],
                  if (segments.isEmpty)
                    Container(width: width, height: 1, color: palette.grey300),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Solicitudes creadas por hora en un día: muestra las horas pico.
class RequestsByHourChart extends StatelessWidget {
  const RequestsByHourChart({super.key, required this.day});

  final DayStats day;

  @override
  Widget build(BuildContext context) {
    final values = [for (var h = 0; h < 24; h++) day.atHour(h)];
    final top = roundAxisTop(values.fold(0, math.max));
    final color = acentoMarca(context);
    return _ChartFrame(
      top: top,
      bars: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var h = 0; h < 24; h++)
            Expanded(
              child: Tooltip(
                triggerMode: TooltipTriggerMode.tap,
                message:
                    '${h.toString().padLeft(2, '0')}:00 · ${values[h]} '
                    '${values[h] == 1 ? 'solicitud' : 'solicitudes'}',
                child: LayoutBuilder(
                  builder: (context, c) => Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: math.min(c.maxWidth * 0.62, 14),
                      height: math.max(1, c.maxHeight * values[h] / top),
                      decoration: BoxDecoration(
                        color: values[h] == 0 ? context.palette.grey300 : color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      xLabels: _XLabels(
        labels: [for (var h = 0; h < 24; h++) '${h}h'],
        every: 6,
      ),
    );
  }
}
