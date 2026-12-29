import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Una lista de 10 en 10 dentro de una pantalla que se desplaza: las filas en
/// un recuadro (o sueltas, si [boxed] es `false`) y, debajo, "1 a 10 de 36" con las flechas.
class PagedList extends StatefulWidget {
  const PagedList({
    super.key,
    required this.count,
    required this.builder,
    this.filter,
    this.boxed = true,
  });

  final int count;
  final IndexedWidgetBuilder builder;

  /// El filtro o la búsqueda: al cambiar vuelve a la primera página.
  final Object? filter;

  /// `false` si cada fila ya trae su propio recuadro.
  final bool boxed;

  static const pageSize = 10;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  int _page = 0;

  @override
  void didUpdateWidget(PagedList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter != widget.filter) _page = 0;
  }

  void _go(int page) {
    setState(() => _page = page);
    Scrollable.maybeOf(context)?.position.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final count = widget.count;
    if (count == 0) return const SizedBox.shrink();
    // Puede encogerse mientras se mira: al aprobar, el usuario sale de aquí.
    final last = (count - 1) ~/ PagedList.pageSize;
    final page = _page > last ? last : _page;
    final start = page * PagedList.pageSize;
    final end = (start + PagedList.pageSize).clamp(0, count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        if (!widget.boxed)
          Column(
            children: [
              for (var i = start; i < end; i++) widget.builder(context, i),
            ],
          )
        else
          Material(
            color: palette.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: palette.borderSubtle),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = start; i < end; i++) ...[
                  if (i > start)
                    Divider(height: 1, thickness: 1, color: palette.divider),
                  widget.builder(context, i),
                ],
              ],
            ),
          ),
        if (last > 0)
          Row(
            children: [
              _arrow(
                Icons.chevron_left_rounded,
                '10 anteriores',
                page > 0 ? () => _go(page - 1) : null,
              ),
              Expanded(
                child: Text(
                  '${start + 1} a $end de $count',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              _arrow(
                Icons.chevron_right_rounded,
                '10 siguientes',
                page < last ? () => _go(page + 1) : null,
              ),
            ],
          ),
      ],
    );
  }

  Widget _arrow(IconData icon, String label, VoidCallback? onPressed) {
    final colors = controlColors(context);
    return IconButton(
      tooltip: label,
      onPressed: onPressed,
      icon: Icon(icon),
      style: IconButton.styleFrom(
        fixedSize: const Size.square(48),
        backgroundColor: colors.primary,
        foregroundColor: AppColores.primary,
        disabledBackgroundColor: colors.disabled,
        disabledForegroundColor: colors.onDisabled,
        side: onPressed == null
            ? BorderSide.none
            : BorderSide(color: colors.primaryBorder, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
