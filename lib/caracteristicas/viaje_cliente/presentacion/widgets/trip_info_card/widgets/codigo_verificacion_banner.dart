import 'package:flutter/material.dart';

import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/entidades/codigo_verificacion_entity.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';

/// Muestra el código de 4 dígitos que el conductor generó al llegar —
/// visible desde que se genera hasta que se valida (el conductor lo pide
/// de viva voz).
///
/// Puramente presentacional: recibe el [codigo] ya resuelto. Antes tenía su
/// propio `StreamBuilder`, pero `ViajeClienteScreen` necesita saber si el
/// banner está visible para agrandar la tarjeta mientras el código se muestra
/// — con el stream acá dentro esa información no salía del widget. El stream
/// vive ahora en la pantalla ([CodigoVerificacionBanner.esVisible] decide el
/// resto), así que sigue habiendo un solo listener sobre el documento.
///
/// Una casilla grande por dígito, para leerlo en voz alta de un vistazo.
class CodigoVerificacionBanner extends StatelessWidget {
  const CodigoVerificacionBanner({super.key, required this.codigo});

  final CodigoVerificacionEntity? codigo;

  /// El banner ocupa espacio solo entre que el código se genera y se valida.
  static bool esVisible(CodigoVerificacionEntity? codigo) =>
      codigo != null && codigo.generado && !codigo.validado;

  @override
  Widget build(BuildContext context) {
    final codigo = this.codigo;
    if (!esVisible(codigo)) return const SizedBox.shrink();

    final palette = context.palette;
    final digitos = codigo!.codigo.split('');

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
          label: digitos.join(' '),
          excludeSemantics: true,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              for (final digito in digitos)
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
                      digito,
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
