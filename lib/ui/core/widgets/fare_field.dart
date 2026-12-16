import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Valor en pesos con separador de miles mientras se escribe: un cuadro
/// centrado que mide lo que mide el número. "Listo" en el teclado confirma,
/// sin tener que cerrarlo para llegar al botón.
class FareField extends StatefulWidget {
  const FareField({
    super.key,
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmitted,
    this.hint = '11.000',
    this.enabled = true,
    this.onTap,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;
  final String hint;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  State<FareField> createState() => _FareFieldState();
}

class _FareFieldState extends State<FareField> {
  final _focusNode = FocusNode();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final error = widget.error;
    final big = TextStyle(
      fontSize: 32,
      height: 1.2,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );
    final errorBorder = border(colors.error, 2);

    final field = TextField(
      controller: widget.controller,
      focusNode: _focusNode,
      enabled: widget.enabled,
      onTap: widget.onTap,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      textAlign: TextAlign.center,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(9),
        _ThousandsFormatter(),
      ],
      onChanged: (_) => widget.onChanged(),
      onSubmitted: (_) => widget.onSubmitted(),
      // Deja a la vista también el botón de abajo al subir el teclado.
      scrollPadding: const EdgeInsets.only(bottom: 96),
      cursorColor: colors.focus,
      style: big,
      decoration: InputDecoration(
        prefixIcon: Padding(
          padding: const EdgeInsets.only(left: 18, right: 8),
          child: Text(
            '\$',
            style: big.copyWith(fontSize: 23, color: palette.textSecondary),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(),
        hintText: widget.hint,
        hintStyle: big.copyWith(
          fontWeight: FontWeight.w700,
          color: palette.textSecondary.withValues(alpha: 0.5),
        ),
        // El ejemplo no reserva su ancho cuando ya hay un número escrito.
        maintainHintSize: false,
        filled: true,
        fillColor: palette.background,
        contentPadding: const EdgeInsets.fromLTRB(0, 12, 20, 12),
        enabledBorder: error == null ? border(colors.border, 1.5) : errorBorder,
        disabledBorder: border(palette.grey300, 1.5),
        focusedBorder: error == null ? border(colors.focus, 2) : errorBorder,
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ListenableBuilder(
            listenable: _focusNode,
            builder: (context, child) => DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  if (_focusNode.hasFocus && error == null)
                    BoxShadow(
                      color: AppColores.primary.withValues(alpha: 0.3),
                      spreadRadius: 4,
                    ),
                ],
              ),
              child: child,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 132),
              child: IntrinsicWidth(child: field),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: colors.error,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          error,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

/// `12000` → `12.000` con el cursor al final.
class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Borrado completo: vacío, no un "0" que hay que borrar otra vez.
    if (newValue.text.isEmpty) return newValue;
    final text = formatCurrencyFromRaw(newValue.text);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
