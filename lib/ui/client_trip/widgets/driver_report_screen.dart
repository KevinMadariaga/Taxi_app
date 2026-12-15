import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/client_trip/view_models/driver_report_view_model.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// "Problemas con el conductor", en la ayuda del viaje.
class DriverReportScreen extends StatefulWidget {
  const DriverReportScreen({
    super.key,
    required this.tripId,
    required this.clientId,
    required this.driverName,
  });

  final String tripId;
  final String clientId;
  final String driverName;

  @override
  State<DriverReportScreen> createState() => _DriverReportScreenState();
}

class _DriverReportScreenState extends State<DriverReportScreen> {
  late final _vm = DriverReportViewModel(
    tripId: widget.tripId,
    clientId: widget.clientId,
    driverName: widget.driverName,
    reports: context.read(),
  );
  final _comment = TextEditingController();

  @override
  void dispose() {
    _vm.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    await _vm.send.execute(_comment.text);
    if (!mounted) return;
    if (_vm.send.result case Error(:final error)) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$error')));
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(
          Icons.check_circle_outline_rounded,
          size: 44,
          color: ctx.palette.successText,
        ),
        title: const Text('Reporte enviado', textAlign: TextAlign.center),
        content: const Text(
          'Gracias por avisarnos. Revisaremos tu reporte.',
          textAlign: TextAlign.center,
        ),
        actions: [
          AppButton(
            label: 'Entendido',
            height: 48,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final heading = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBarNeutra(context, titulo: 'Problemas con el conductor'),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListenableBuilder(
            listenable: Listenable.merge([_vm, _vm.send]),
            builder: (context, _) => SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                20 + MediaQuery.viewPaddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.driverName.isNotEmpty) ...[
                    Text(
                      'Conductor: ${widget.driverName}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('¿Qué problema tuviste?', style: heading),
                  const SizedBox(height: 12),
                  for (final reason in DriverReportViewModel.reasons) ...[
                    _ReasonTile(
                      text: reason,
                      selected: _vm.selected.contains(reason),
                      onTap: () => _vm.toggle(reason),
                    ),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 8),
                  Text('Comentario (opcional)', style: heading),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _comment,
                    minLines: 4,
                    maxLines: null,
                    maxLength: 300,
                    // "Listo" cierra el teclado en vez de saltar de línea.
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Cuéntanos qué pasó...',
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppButton(
                    label: 'Enviar reporte',
                    loading: _vm.send.running,
                    onPressed: _vm.selected.isEmpty ? null : _send,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReasonTile extends StatelessWidget {
  const _ReasonTile({
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    return Semantics(
      checked: selected,
      child: Material(
        color: selected
            ? Color.alphaBlend(
                AppColores.primary.withValues(alpha: 0.12),
                palette.surface,
              )
            : palette.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? colors.focus : colors.border,
            width: selected ? 2 : 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: selected ? colors.focus : colors.border,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      color: palette.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
