import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/modelos/vehicle_type.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/themes/control_colors.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/fare_field.dart';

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
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.subtitle,
                  textAlign: TextAlign.center,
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
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Puedes ajustar el monto antes de confirmar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: palette.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                FareField(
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
    final colors = controlColors(context);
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
            color: selected ? colors.focus : colors.border,
            width: selected ? 2 : 1.5,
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
                Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 22,
                    color: colors.focus,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
