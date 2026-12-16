import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/completed_trips_body.dart';
import 'package:taxi_app/ui/driver_earnings/view_models/driver_earnings_view_model.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import 'earnings_charts.dart';

const _months = [
  'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', //
  'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
];

/// "Mis ganancias": lo de hoy arriba y, debajo, por día, semana o mes.
class DriverEarningsScreen extends StatefulWidget {
  const DriverEarningsScreen({super.key});

  @override
  State<DriverEarningsScreen> createState() => _DriverEarningsScreenState();
}

class _DriverEarningsScreenState extends State<DriverEarningsScreen> {
  late final _vm = DriverEarningsViewModel(
    auth: context.read(),
    trips: context.read(),
  );

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _vm.day,
      firstDate: DateTime(2020),
      lastDate: _vm.today,
    );
    if (picked != null && mounted) _vm.setDay(picked);
  }

  void _showDay(DateTime date, Earnings earnings) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 400),
      title: Text(
        '${weekdays[date.weekday - 1]} ${DateFormat('d/MM/yyyy').format(date)}',
        textAlign: TextAlign.center,
      ),
      content: Column(
        spacing: 4,
        children: [
          Text(
            '\$${formatCurrency(earnings.earned)}',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.w800,
              color: context.palette.successText,
            ),
          ),
          Text(earnings.trips == 1 ? '1 viaje' : '${earnings.trips} viajes'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Mis ganancias'),
    body: ListenableBuilder(
      listenable: _vm,
      builder: (context, _) => CompletedTripsBody(
        vm: _vm,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.paddingOf(context).bottom + 32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Today(date: _vm.today, earnings: _vm.onDay(_vm.today)),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  for (final option in EarningsPeriod.values)
                    ChipSeleccion(
                      texto: option.label,
                      seleccionado: option == _vm.period,
                      onSeleccionar: () => _vm.setPeriod(option),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              switch (_vm.period) {
                EarningsPeriod.day => _ChartCard(
                  title: 'Rendimiento por turno',
                  trailing: TextButton.icon(
                    onPressed: _pickDay,
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text(DateFormat('d/MM/yyyy').format(_vm.day)),
                  ),
                  child: ShiftsChart(
                    shifts: {
                      for (final shift in Shift.values)
                        shift: _vm.inShift(shift),
                    },
                    bestHour: _vm.bestHour,
                  ),
                ),
                EarningsPeriod.week => _ChartCard(
                  title: 'Viajes por día',
                  trailing: _WeekPicker(
                    starts: _vm.weekStarts,
                    selected: _vm.week,
                    onChanged: _vm.openWeek,
                  ),
                  child: BarsChart(
                    bars: [
                      for (final (:date, :earnings) in _vm.weekDays)
                        (
                          label: weekdays[date.weekday - 1].substring(0, 3),
                          detail: '${date.day}',
                          trips: earnings.trips,
                          onTap: () => _showDay(date, earnings),
                        ),
                    ],
                  ),
                ),
                EarningsPeriod.month => _ChartCard(
                  title: 'Viajes por semana',
                  child: Column(
                    spacing: 12,
                    children: [
                      BarsChart(
                        bars: [
                          for (final (i, week) in _vm.monthWeeks.indexed)
                            (
                              label: DateFormat(
                                'd/MM',
                              ).format(_vm.weekStarts[i]),
                              detail: null,
                              trips: week.trips,
                              onTap: () => _vm.openWeek(i),
                            ),
                        ],
                      ),
                      _MonthPicker(
                        selected: _vm.month,
                        onChanged: _vm.setMonth,
                      ),
                    ],
                  ),
                ),
              },
              const SizedBox(height: 16),
              _Total(period: _vm.period, earnings: _vm.total),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Today extends StatelessWidget {
  const _Today({required this.date, required this.earnings});

  final DateTime date;
  final Earnings earnings;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final style = TextStyle(
      fontSize: 13.5,
      fontWeight: FontWeight.w600,
      color: palette.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: palette.successText.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.successText.withValues(alpha: 0.30)),
      ),
      child: Column(
        spacing: 8,
        children: [
          Text(
            'Ganancias de hoy, '
            '${weekdays[date.weekday - 1].toLowerCase()} ${date.day}',
            textAlign: TextAlign.center,
            style: style,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '\$${formatCurrency(earnings.earned)}',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: palette.successText,
              ),
            ),
          ),
          Text(
            earnings.trips == 1
                ? '1 viaje hoy'
                : '${earnings.trips} viajes hoy',
            style: style,
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.trailing});

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          // Con letra grande no caben en la misma línea.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: palette.textPrimary,
                ),
              ),
              ?trailing,
            ],
          ),
          child,
        ],
      ),
    );
  }
}

class _WeekPicker extends StatelessWidget {
  const _WeekPicker({
    required this.starts,
    required this.selected,
    required this.onChanged,
  });

  final List<DateTime> starts;
  final int selected;
  final ValueChanged<int> onChanged;

  static String _range(DateTime start) {
    final end = DateTime(start.year, start.month, start.day + 6);
    return '${DateFormat('d/MM').format(start)} – '
        '${DateFormat('d/MM').format(end)}';
  }

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: selected,
        borderRadius: BorderRadius.circular(12),
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.palette.textPrimary,
        ),
        items: [
          for (final (i, start) in starts.indexed)
            DropdownMenuItem(value: i, child: Text(_range(start))),
        ],
        onChanged: (value) {
          if (value != null) onChanged(value);
        },
      ),
    ),
  );
}

class _MonthPicker extends StatelessWidget {
  const _MonthPicker({required this.selected, required this.onChanged});

  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      spacing: 8,
      children: [
        for (final (i, month) in _months.indexed)
          ChipSeleccion(
            texto: month,
            seleccionado: selected == i + 1,
            onSeleccionar: () => onChanged(i + 1),
          ),
      ],
    ),
  );
}

class _Total extends StatelessWidget {
  const _Total({required this.period, required this.earnings});

  final EarningsPeriod period;
  final Earnings earnings;

  @override
  Widget build(BuildContext context) {
    final suffix = period.label.toLowerCase();
    final palette = context.palette;
    return Row(
      spacing: 12,
      children: [
        _card(
          palette,
          icon: Icons.receipt_long_rounded,
          label: 'Viajes $suffix',
          value: '${earnings.trips}',
          color: AppColores.primary,
        ),
        _card(
          palette,
          icon: Icons.payments_rounded,
          label: 'Ganado $suffix',
          value: '\$${formatCurrency(earnings.earned)}',
          color: palette.successText,
        ),
      ],
    );
  }

  static Widget _card(
    AppPalette palette, {
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Icon(icon, color: color, size: 22),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: palette.textSecondary),
          ),
        ],
      ),
    ),
  );
}
