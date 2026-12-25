import 'dart:async';

import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/driver_request_exceptions.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/fare_field.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/driver_home/view_models/driver_home_view_model.dart';
import 'package:taxi_app/utils/result.dart';

/// Proponer otro valor para la solicitud abierta. Al enviarla, confirma.
Future<void> showCounterofferSheet(
  BuildContext context,
  DriverHomeViewModel vm,
) async {
  final clientFare = vm.selected?.fare;
  final sent = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.palette.surface,
    // Más claro que el de Material: el mapa sigue reconociéndose detrás.
    barrierColor: Colors.black.withValues(alpha: 0.32),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CounterofferSheet(vm: vm, clientFare: clientFare),
  );
  if (sent == null || !context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SentDialog(fare: sent),
  );
}

class _CounterofferSheet extends StatefulWidget {
  const _CounterofferSheet({required this.vm, required this.clientFare});

  final DriverHomeViewModel vm;
  final double? clientFare;

  @override
  State<_CounterofferSheet> createState() => _CounterofferSheetState();
}

class _CounterofferSheetState extends State<_CounterofferSheet> {
  late final _options = DriverHomeViewModel.counterofferOptions(
    widget.clientFare,
  );

  /// Abre con la sugerencia más baja puesta: se envía tal cual, se elige otra
  /// o se escribe. El teclado solo sale al tocar el campo.
  late final _controller = TextEditingController(
    text: formatCurrency(_options.first),
  );
  String? _error;

  late final String? _requestId;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _requestId = widget.vm.selected?.id;
    widget.vm.addListener(_closeIfGone);
  }

  /// Otro la tomó o la cancelaron con la hoja abierta: se cierra sola, para no
  /// ofertar sobre nada ni tapar el aviso del inicio.
  void _closeIfGone() {
    if (_closing || widget.vm.selected?.id == _requestId) return;
    _closing = true;
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  int get _fare =>
      int.tryParse(_controller.text.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;

  void _pick(int fare) {
    _controller.text = formatCurrency(fare);
    setState(() => _error = null);
  }

  Future<void> _send() async {
    final send = widget.vm.sendCounteroffer;
    if (send.running) return;
    final fare = _fare;
    final error = DriverHomeViewModel.validateCounteroffer(fare);
    setState(() => _error = error);
    if (error != null) return;
    await send.execute(fare.toDouble());
    if (!mounted || _closing) return;
    switch (send.result) {
      case Ok():
        _closing = true;
        Navigator.of(context).pop(fare);
      // Sin saldo, sin identidad o sin tarjeta: se cierra y el inicio muestra
      // su diálogo (RF-19, 002 RF-48, 004 RF-19).
      case Error(
        error: InsufficientBalanceException() ||
            IdentityRequiredException() ||
            CardRequiredException(),
      ):
        _closing = true;
        Navigator.of(context).pop();
      case Error(:final error):
        setState(() => _error = '$error');
      case null:
    }
  }

  @override
  void dispose() {
    widget.vm.removeListener(_closeIfGone);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final clientFare = widget.clientFare;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListenableBuilder(
            listenable: widget.vm.sendCounteroffer,
            builder: (context, _) {
              final sending = widget.vm.sendCounteroffer.running;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  20,
                  0,
                  20,
                  (keyboard > 0
                          ? 0
                          : MediaQuery.viewPaddingOf(context).bottom) +
                      16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Tu contraoferta',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 20,
                        color: palette.textPrimary,
                      ),
                    ),
                    if (clientFare != null) ...[
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          text: 'El cliente ofrece ',
                          children: [
                            TextSpan(
                              text: '\$${formatCurrency(clientFare)}',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: palette.successText,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          color: palette.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in _options)
                          _FareOption(
                            fare: option,
                            selected: option == _fare,
                            onTap: sending ? null : () => _pick(option),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'O escribe otro valor',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FareField(
                      controller: _controller,
                      error: _error,
                      enabled: !sending,
                      // Todo seleccionado: escribir reemplaza la sugerencia.
                      onTap: () => _controller.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: _controller.text.length,
                      ),
                      onChanged: () => setState(() => _error = null),
                      onSubmitted: _send,
                    ),
                    // Con el teclado abierto taparía "Enviar"; ya se vio al abrir.
                    if (widget.vm.owesPenalty && keyboard == 0) ...[
                      const SizedBox(height: 12),
                      PenaltyNotice(fare: _fare, forDriver: true),
                    ],
                    const SizedBox(height: 16),
                    AppButton(
                      label: 'Enviar contraoferta',
                      loading: sending,
                      onPressed: _send,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Valor sugerido; resaltado si es el que se va a enviar.
class _FareOption extends StatelessWidget {
  const _FareOption({
    required this.fare,
    required this.selected,
    required this.onTap,
  });

  final int fare;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = controlColors(context);
    return ChoiceChip(
      label: Text('\$${formatCurrency(fare)}'),
      selected: selected,
      onSelected: onTap == null ? null : (_) => onTap!(),
      showCheckmark: false,
      labelStyle: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: selected ? Colors.white : palette.textPrimary,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      // Mismos tonos que `AppButton`: principal la elegida, secundario el resto.
      color: WidgetStatePropertyAll(
        selected
            ? colors.primary
            : (isDark ? palette.grey200 : palette.surface),
      ),
      side: BorderSide(
        color: selected ? colors.primaryBorder : colors.border,
        width: selected ? 2 : 1.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }
}

/// Se cierra solo a los 3 s.
class _SentDialog extends StatefulWidget {
  const _SentDialog({required this.fare});

  final int fare;

  @override
  State<_SentDialog> createState() => _SentDialogState();
}

class _SentDialogState extends State<_SentDialog> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), () {
      // Solo si sigue encima: si el cliente aceptó en estos 3 s ya se está
      // en el viaje, y un `pop` sacaría de ahí al conductor.
      if (ModalRoute.of(context)?.isCurrent ?? false) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.palette.surface,
    constraints: const BoxConstraints(maxWidth: 420),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.check_circle_rounded,
          color: context.palette.successText,
          size: 56,
        ),
        const SizedBox(height: 12),
        Text(
          'Contraoferta enviada',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            color: context.palette.textPrimary,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Le propusiste \$${formatCurrency(widget.fare)} al cliente',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.palette.textSecondary, fontSize: 15),
        ),
      ],
    ),
  );
}
