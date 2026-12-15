import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';

/// Valor en pesos con separador de miles mientras se escribe. "Listo" en el
/// teclado confirma, sin tener que cerrarlo para llegar al botón.
class FareField extends StatelessWidget {
  const FareField({
    super.key,
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmitted,
    this.enabled = true,
    this.onTap,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasError = error != null;
    final big = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    OutlineInputBorder border(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color, width: width),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          enabled: enabled,
          onTap: onTap,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(9),
            _ThousandsFormatter(),
          ],
          onChanged: (_) => onChanged(),
          onSubmitted: (_) => onSubmitted(),
          // Deja a la vista también el botón de abajo al subir el teclado.
          scrollPadding: const EdgeInsets.only(bottom: 96),
          cursorColor: AppColores.primary,
          style: big,
          decoration: InputDecoration(
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 6),
              child: Text(
                '\$',
                style: big.copyWith(color: palette.textSecondary),
              ),
            ),
            prefixIconConstraints: const BoxConstraints(),
            hintText: '11.000',
            hintStyle: big.copyWith(
              fontWeight: FontWeight.w700,
              color: palette.textSecondary.withValues(alpha: 0.5),
            ),
            filled: true,
            fillColor: palette.background,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            enabledBorder: hasError
                ? border(AppColores.error, 1.8)
                : border(palette.grey300, 1.2),
            disabledBorder: border(palette.grey300, 1.2),
            focusedBorder: border(
              hasError ? AppColores.error : AppColores.primary,
              1.8,
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          child: !hasError
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 6, left: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        size: 15,
                        color: AppColores.error,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          error!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColores.error,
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
