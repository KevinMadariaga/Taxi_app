import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';

/// Vehículo y valor elegidos en [showVehicleFareSheet]. [digits] puede venir
/// con separador de miles.
typedef VehicleFare = ({VehicleType vehicle, String digits});

/// Carro o moto con su precio y el valor editable. Nada se aplica hasta
/// confirmar, así se pueden comparar los dos precios antes de decidir.
/// La usan "Elige tu vehículo" (antes de pedir) y "Editar oferta" (mientras
/// se busca conductor).
///
/// `null` si cerró sin confirmar.
Future<VehicleFare?> showVehicleFareSheet(
  BuildContext context, {
  required VehicleType initial,
  required String Function(VehicleType type) fareFor,
  required String? Function(String digits, VehicleType type) validate,
  String title = 'Elige tu vehículo',
  String subtitle = 'El precio sugerido cambia según el vehículo.',
  String action = 'Confirmar vehículo',
}) {
  return showModalBottomSheet<VehicleFare>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: context.palette.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _VehicleFareSheet(
      initial: initial,
      fareFor: fareFor,
      validate: validate,
      title: title,
      subtitle: subtitle,
      action: action,
    ),
  );
}

class _VehicleFareSheet extends StatefulWidget {
  const _VehicleFareSheet({
    required this.initial,
    required this.fareFor,
    required this.validate,
    required this.title,
    required this.subtitle,
    required this.action,
  });

  final VehicleType initial;
  final String Function(VehicleType type) fareFor;
  final String? Function(String digits, VehicleType type) validate;
  final String title;
  final String subtitle;
  final String action;

  @override
  State<_VehicleFareSheet> createState() => _VehicleFareSheetState();
}

class _VehicleFareSheetState extends State<_VehicleFareSheet> {
  late VehicleType _selected = widget.initial;
  late final _fare = TextEditingController(
    text: formatCurrencyFromRaw(widget.fareFor(_selected)),
  );
  String? _error;

  @override
  void dispose() {
    _fare.dispose();
    super.dispose();
  }

  /// Cambiar de vehículo recarga su precio: un monto editado para carro no
  /// tiene sentido en moto.
  void _select(VehicleType type) {
    if (_selected == type) return;
    setState(() {
      _selected = type;
      _error = null;
      _fare.text = formatCurrencyFromRaw(widget.fareFor(type));
    });
  }

  void _confirm() {
    final error = widget.validate(_fare.text, _selected);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(
      context,
    ).pop<VehicleFare>((vehicle: _selected, digits: _fare.text));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;

    // Sin animación propia: `viewInsets` ya cambia cuadro a cuadro con el
    // teclado; animarlo encima lo hacía llegar tarde y tapaba el campo.
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              (keyboard > 0 ? 0 : media.viewPadding.bottom) + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.title,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.subtitle,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final type in VehicleType.values) ...[
                      if (type != VehicleType.values.first)
                        const SizedBox(width: 12),
                      Expanded(
                        child: _VehicleOption(
                          type: type,
                          fare: widget.fareFor(type),
                          selected: _selected == type,
                          onTap: () => _select(type),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  'Valor del servicio',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Puedes ajustar el monto antes de confirmar.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                _FareField(
                  controller: _fare,
                  error: _error,
                  onChanged: () {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: _confirm,
                ),
                const SizedBox(height: 16),
                AppButton(label: widget.action, onPressed: _confirm),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Valor en pesos con separador de miles mientras se escribe. "Listo" en el
/// teclado confirma, sin tener que cerrarlo para llegar al botón.
class _FareField extends StatelessWidget {
  const _FareField({
    required this.controller,
    required this.error,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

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
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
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

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.type,
    required this.fare,
    required this.selected,
    required this.onTap,
  });

  final VehicleType type;
  final String fare;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final image = type == VehicleType.moto
        ? 'assets/img/moto.png'
        : 'assets/img/carro.png';

    return Semantics(
      button: true,
      selected: selected,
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
            color: selected ? AppColores.primary : palette.borderSubtle,
            width: selected ? 2 : 1.2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Ilustraciones 512×512 con aire alrededor: un poco más altas.
                      Image.asset(image, height: 76, fit: BoxFit.contain),
                      const SizedBox(height: 10),
                      Text(
                        type.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: palette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '\$${formatCurrencyFromRaw(fare)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: selected
                              ? palette.textPrimary
                              : palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (selected)
                const Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 22,
                    color: AppColores.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
