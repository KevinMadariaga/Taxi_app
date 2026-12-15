import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// El código que el pasajero le dicta al conductor: una casilla grande por
/// dígito, para leerlo en voz alta de un vistazo.
class PickupCodeBanner extends StatelessWidget {
  const PickupCodeBanner({super.key, required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final digits = code.split('');
    return Column(
      children: [
        Text(
          'Tu código de este viaje',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          label: digits.join(' '),
          excludeSemantics: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              for (final digit in digits)
                Container(
                  width: 60,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: palette.brandChipBackground,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColores.primary, width: 2),
                  ),
                  child: FittedBox(
                    child: Text(
                      digit,
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w800,
                        color: palette.textPrimary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
