import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// "¿Sigues buscando?": propone cambiar el valor cuando la búsqueda lleva
/// rato sin conductor. Devuelve el nuevo valor, o `null` si sigue con el
/// actual.
///
/// No se descarta tocando afuera ni con atrás: el silencio es lo que cancela
/// la búsqueda, así que tiene que ser una decisión explícita.
Future<double?> showChangeOfferDialog(
  BuildContext context, {
  required double currentFare,
  required String? Function(String digits) validate,
  VoidCallback? onNotifyMe,
}) {
  return showDialog<double>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ChangeOfferDialog(
      currentFare: currentFare,
      validate: validate,
      onNotifyMe: onNotifyMe,
    ),
  );
}

class _ChangeOfferDialog extends StatefulWidget {
  const _ChangeOfferDialog({
    required this.currentFare,
    required this.validate,
    this.onNotifyMe,
  });

  final double currentFare;
  final String? Function(String digits) validate;

  /// "Avísame cuando haya un conductor". Se llama con el diálogo ya cerrado.
  final VoidCallback? onNotifyMe;

  @override
  State<_ChangeOfferDialog> createState() => _ChangeOfferDialogState();
}

class _ChangeOfferDialogState extends State<_ChangeOfferDialog> {
  late final TextEditingController _controller;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initial = formatCurrency(widget.currentFare);
    // Preseleccionado: escribir reemplaza el valor de una vez.
    _controller = TextEditingController(text: initial)
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    final formatted = formatCurrencyFromRaw(value);
    _controller.value = TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
    if (_error != null) setState(() => _error = null);
  }

  void _confirm() {
    final digits = _controller.text.replaceAll(RegExp(r'[^0-9]'), '');
    final error = widget.validate(digits);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, double.parse(digits));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
    return PopScope(
      canPop: false,
      child: AlertDialog(
        // Con el teclado abierto en teléfonos chicos el contenido no entra.
        scrollable: true,
        backgroundColor: palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        constraints: const BoxConstraints(maxWidth: 420),
        title: Text(
          '¿Sigues buscando?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            color: palette.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Aún no encontramos un conductor.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Puedes cambiar el valor de tu oferta para conseguir uno más '
              'rápido, o continuar buscando con el valor actual.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: palette.textSecondary),
            ),
            const SizedBox(height: 18),
            Text(
              'Valor del servicio',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 13,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.done,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: _onChanged,
              onSubmitted: (_) => _confirm(),
              textAlign: TextAlign.center,
              cursorColor: AppColores.primary,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 22,
                color: palette.textPrimary,
              ),
              decoration: InputDecoration(
                prefix: const Text('\$ '),
                // Espejo transparente del prefijo: el número queda centrado
                // de verdad y no corrido a la derecha por el '$'.
                suffix: const Text(
                  '\$ ',
                  style: TextStyle(color: Colors.transparent),
                ),
                hintText: 'Ej: 11.000',
                errorText: _error,
                errorMaxLines: 2,
                filled: true,
                fillColor: palette.background,
                enabledBorder: border(palette.grey300, 1.2),
                focusedBorder: border(AppColores.primary, 1.8),
                errorBorder: border(AppColores.error, 1.8),
                focusedErrorBorder: border(AppColores.error, 1.8),
              ),
            ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actions: [
          // Apilados a lo ancho: en media caja "Continuar buscando" no entra.
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                label: 'Cambiar oferta',
                height: 50,
                onPressed: _confirm,
              ),
              const SizedBox(height: 10),
              AppButton(
                label: 'Continuar buscando',
                height: 50,
                secondary: true,
                onPressed: () => Navigator.pop(context),
              ),
              if (widget.onNotifyMe != null) ...[
                const SizedBox(height: 4),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: palette.textPrimary,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.onNotifyMe!();
                  },
                  child: const Text(
                    'Avísame cuando haya un conductor',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
