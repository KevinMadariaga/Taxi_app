import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/day_stats.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/admin_stats_view_model.dart';
import 'stats_charts.dart';

const _months = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

String _shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// Sección "Estadísticas" del panel admin: cómo va el flujo de solicitudes.
/// Indicadores del día elegido (hoy por defecto), resultados por día en
/// barras apiladas, solicitudes por hora y la tabla con los números.
class AdminStatsScreen extends StatefulWidget {
  const AdminStatsScreen({super.key});

  @override
  State<AdminStatsScreen> createState() => _AdminStatsScreenState();
}

class _AdminStatsScreenState extends State<AdminStatsScreen> {
  late final _vm = AdminStatsViewModel(stats: context.read());

  @override
  void dispose() {
    _vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Estadísticas'),
    body: ListenableBuilder(listenable: _vm, builder: (context, _) => _body()),
  );

  Widget _body() {
    final palette = context.palette;
    if (_vm.failed) {
      return SingleChildScrollView(
        child: LoadError(
          title: 'No se pudieron cargar las estadísticas',
          loading: false,
          onRetry: _vm.retry,
        ),
      );
    }
    final days = _vm.days;
    if (days == null) return const Center(child: CircularProgressIndicator());
    final day = _vm.selectedDay;
    final dayTitle = _vm.isToday ? 'Hoy' : _shortDate(day.day);

    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 900;
        final byDay = _Card(
          title: 'Resultado por día',
          subtitle: 'Toca un día para ver su detalle',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OutcomesByDayChart(
                days: days,
                selected: _vm.selectedIndex,
                onSelect: _vm.select,
              ),
              const SizedBox(height: 12),
              const ChartLegend(items: OutcomeColors.legend),
            ],
          ),
        );
        final byHour = _Card(
          title: 'Solicitudes por hora',
          subtitle: dayTitle,
          child: RequestsByHourChart(day: day),
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _RangePicker(value: _vm.range, onChanged: _vm.setRange),
                  const SizedBox(height: 14),
                  if (_vm.isEmpty) ...[
                    const _NoDataNotice(),
                    const SizedBox(height: 14),
                  ],
                  Text(
                    dayTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _Indicators(day: day),
                  const SizedBox(height: 16),
                  if (wide)
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: byDay),
                          const SizedBox(width: 16),
                          Expanded(child: byHour),
                        ],
                      ),
                    )
                  else ...[
                    byDay,
                    const SizedBox(height: 16),
                    byHour,
                  ],
                  const SizedBox(height: 16),
                  _Card(
                    title: 'Últimos ${_vm.range} días',
                    child: _Table(days: days),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RangePicker extends StatelessWidget {
  const _RangePicker({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final d in AdminStatsViewModel.ranges)
          ChipSeleccion(
            texto: 'Últimos $d días',
            seleccionado: value == d,
            onSeleccionar: () => onChanged(d),
          ),
      ],
    );
  }
}

class _NoDataNotice extends StatelessWidget {
  const _NoDataNotice();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: acentoMarca(context)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Todavía no hay solicitudes en este periodo. Las estadísticas '
              'se cuentan desde que se activó este panel.',
              style: TextStyle(color: palette.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// Los números del día en tarjetas grandes: 2 columns en teléfono, 3 en
/// tablet y 5 en pantallas anchas.
class _Indicators extends StatelessWidget {
  const _Indicators({required this.day});

  final DayStats day;

  @override
  Widget build(BuildContext context) {
    final items = [
      (Icons.receipt_long_rounded, 'Creadas', '${day.created}', null),
      (
        Icons.person_rounded,
        'Usuarios que pidieron',
        '${day.uniqueClients}',
        null,
      ),
      (
        Icons.check_circle_rounded,
        'Completadas',
        '${day.completed}',
        OutcomeColors.completed,
      ),
      (
        Icons.cancel_rounded,
        'Canceladas',
        '${day.cancelled}',
        OutcomeColors.cancelled,
      ),
      (
        Icons.percent_rounded,
        'Tasa de completado',
        '${(day.completionRate * 100).round()}%',
        null,
      ),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final columns = c.maxWidth < 600
            ? 2
            : c.maxWidth < 1000
            ? 3
            : 5;
        const gap = 10.0;
        final width = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (icon, title, value, color) in items)
              SizedBox(
                width: width,
                child: _Indicator(
                  icon: icon,
                  title: title,
                  value: value,
                  color: color,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _Indicator extends StatelessWidget {
  const _Indicator({
    required this.icon,
    required this.title,
    required this.value,
    this.color,
  });

  final IconData icon;
  final String title;
  final String value;

  /// El del resultado (completadas/canceladas); si no, el acento de marca.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final c = color ?? acentoMarca(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 22),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: palette.textPrimary,
              ),
            ),
          ),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.child, this.subtitle});

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: palette.textPrimary,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: TextStyle(fontSize: 12.5, color: palette.textSecondary),
            ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

/// Los números en tabla (lo más nuevo arriba), con totales del periodo:
/// la lectura exacta que no depende de los colores de la gráfica.
class _Table extends StatelessWidget {
  const _Table({required this.days});

  final List<DayStats> days;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    int sum(int Function(DayStats) f) => days.fold(0, (s, d) => s + f(d));
    final totalStyle = TextStyle(
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    DataRow row(List<String> cells, {TextStyle? style}) => DataRow(
      cells: [for (final t in cells) DataCell(Text(t, style: style))],
    );
    return SingleChildScrollView(
      // En teléfono la tabla es más ancha que la pantalla: se desplaza de
      // lado en vez de apretar las columns.
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingTextStyle: TextStyle(
          fontWeight: FontWeight.w700,
          color: palette.textSecondary,
        ),
        dataTextStyle: TextStyle(color: palette.textPrimary),
        columnSpacing: 20,
        horizontalMargin: 4,
        columns: const [
          DataColumn(label: Text('Día')),
          DataColumn(label: Text('Creadas'), numeric: true),
          DataColumn(label: Text('Completadas'), numeric: true),
          DataColumn(label: Text('Canceladas'), numeric: true),
          DataColumn(label: Text('Sin respuesta'), numeric: true),
          DataColumn(label: Text('Usuarios'), numeric: true),
        ],
        rows: [
          row([
            'Total',
            '${sum((d) => d.created)}',
            '${sum((d) => d.completed)}',
            '${sum((d) => d.cancelled)}',
            '${sum((d) => d.unanswered)}',
            '—',
          ], style: totalStyle),
          for (final d in days.reversed)
            row([
              _shortDate(d.day),
              '${d.created}',
              '${d.completed}',
              '${d.cancelled}',
              '${d.unanswered}',
              '${d.uniqueClients}',
            ]),
        ],
      ),
    );
  }
}
