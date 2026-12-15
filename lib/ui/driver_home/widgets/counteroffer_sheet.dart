import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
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
    backgroundColor: context.palette.surface,
    // Más claro que el de Material: el mapa sigue reconociéndose detrás.
    barrierColor: Colors.black.withValues(alpha: 0.32),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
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

  // Abre con la sugerencia más baja ya escrita y seleccionada: se deja tal
  // cual o se reemplaza escribiendo encima.
  late final _fare = TextEditingController.fromValue(
    _selectedText(_options[0]),
  );
  String? _error;

  static TextEditingValue _selectedText(int fare) => TextEditingValue(
    text: '$fare',
    selection: TextSelection(baseOffset: 0, extentOffset: '$fare'.length),
  );

  Future<void> _send() async {
    final fare = int.tryParse(_fare.text) ?? 0;
    if (fare <= 0) {
      setState(() => _error = 'Ingresa un valor válido');
      return;
    }
    setState(() => _error = null);
    final send = widget.vm.sendCounteroffer;
    await send.execute(fare.toDouble());
    if (!mounted) return;
    switch (send.result) {
      case Ok():
        Navigator.of(context).pop(fare);
      case Error(:final error):
        setState(() => _error = '$error');
      case null:
    }
  }

  @override
  void dispose() {
    _fare.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final bottom = keyboard > 0
        ? keyboard
        : MediaQuery.viewPaddingOf(context).bottom;
    return ListenableBuilder(
      listenable: widget.vm.sendCounteroffer,
      builder: (context, _) {
        final sending = widget.vm.sendCounteroffer.running;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottom + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36.w,
                  height: 4.h,
                  margin: EdgeInsets.only(bottom: 12.h),
                  decoration: BoxDecoration(
                    color: palette.grey300,
                    borderRadius: BorderRadius.circular(2.r),
                  ),
                ),
              ),
              Text(
                'Enviar contraoferta',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18.sp,
                  color: palette.textPrimary,
                ),
              ),
              SizedBox(height: 8.h),
              Text(
                'Oferta actual del cliente: '
                '\$${formatCurrency(widget.clientFare ?? 0)}',
                style: TextStyle(color: palette.textSecondary),
              ),
              SizedBox(height: 10.h),
              TextField(
                controller: _fare,
                autofocus: true,
                enabled: !sending,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(9),
                ],
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  hintText: 'Ej: 11000',
                  errorText: _error,
                  errorMaxLines: 3,
                  border: const OutlineInputBorder(),
                ),
              ),
              SizedBox(height: 10.h),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in _options)
                    ActionChip(
                      label: Text('\$${formatCurrency(option)}'),
                      onPressed: sending
                          ? null
                          : () => _fare.value = _selectedText(option),
                    ),
                ],
              ),
              SizedBox(height: 12.h),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColores.buttonPrimary,
                  foregroundColor: AppColores.ink900,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: sending ? null : _send,
                child: sending
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Enviar contraoferta'),
              ),
            ],
          ),
        );
      },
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
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18.r)),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle, color: AppColores.success, size: 56),
        SizedBox(height: 12.h),
        Text(
          'Contraoferta enviada',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 17.sp,
            color: context.palette.textPrimary,
          ),
        ),
        SizedBox(height: 6.h),
        Text(
          'Se hizo contraoferta de \$${formatCurrency(widget.fare)}',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: context.palette.textSecondary,
            fontSize: 14.sp,
          ),
        ),
      ],
    ),
  );
}
