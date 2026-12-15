import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:taxi_app/caracteristicas/verificacion_recogida/dominio/casos_uso/validar_codigo_verificacion_usecase.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Bottom sheet donde el conductor ingresa el código de 4 dígitos que el
/// cliente le dijo de viva voz — reemplaza la transición directa
/// (enCamino→enRuta) que antes ocurría con un simple tap en "Comenzar
/// ruta".
///
/// [onValidar] es la llamada al viewmodel (`validarCodigoRecogida`); este
/// widget solo maneja el input y el feedback de error, sin tocar Firestore
/// directamente.
class CodigoVerificacionSheet extends StatefulWidget {
  const CodigoVerificacionSheet({super.key, required this.onValidar});

  final Future<ResultadoValidacionCodigo> Function(String codigo) onValidar;

  // Había un parámetro `isValidating`: se evaluaba UNA vez al abrir el sheet
  // y `build` nunca lo leía — el estado de carga real lo lleva `_validando`
  // acá dentro. Una API que miente; se retiró.
  static Future<bool?> mostrar(
    BuildContext context, {
    required Future<ResultadoValidacionCodigo> Function(String codigo)
    onValidar,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => CodigoVerificacionSheet(onValidar: onValidar),
    );
  }

  @override
  State<CodigoVerificacionSheet> createState() =>
      _CodigoVerificacionSheetState();
}

class _CodigoVerificacionSheetState extends State<CodigoVerificacionSheet> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _validando = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // `onSubmitted` del teclado también entra acá, no solo el botón: sin este
    // guard, tocar "Listo" con una validación en vuelo lanzaba una segunda.
    if (_validando) return;

    final codigo = _controller.text.trim();
    if (codigo.length != 4) {
      setState(() => _error = 'Ingresa los 4 dígitos.');
      return;
    }

    setState(() {
      _validando = true;
      _error = null;
    });

    final resultado = await widget.onValidar(codigo);

    if (!mounted) return;
    setState(() => _validando = false);

    switch (resultado) {
      case ResultadoValidacionCodigo.correcto:
        Navigator.of(context).pop(true);
        break;
      case ResultadoValidacionCodigo.incorrecto:
        setState(() => _error = 'Código incorrecto, verifica con el cliente.');
        break;
      case ResultadoValidacionCodigo.noGenerado:
        setState(
          () => _error = 'Todavía no se generó un código para este viaje.',
        );
        break;
      case ResultadoValidacionCodigo.enProceso:
        // Intento duplicado: la validación en vuelo ya va a resolver.
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // `viewInsets.bottom` (teclado) empuja la hoja hacia arriba; cuando el
    // teclado NO está visible hay que respetar igual el inset físico de abajo
    // —barra de navegación de Android, home indicator de iOS— o los botones
    // quedan pegados a la barra. Antes solo se miraba el teclado.
    final insetTeclado = media.viewInsets.bottom;
    final insetSistema = insetTeclado > 0 ? 0.0 : media.viewPadding.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: insetTeclado),
      child: Container(
        padding: EdgeInsets.fromLTRB(20, 20, 20, 24 + insetSistema),
        decoration: BoxDecoration(
          color: context.palette.cardBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: context.palette.grey300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Código de verificación',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 18,
                color: context.palette.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pídele al cliente el código de 4 dígitos que ve en su pantalla.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: context.palette.textSecondary,
              ),
            ),
            const SizedBox(height: 18),
            _CasillasCodigo(
              controller: _controller,
              conError: _error != null,
              onSubmitted: _submit,
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: controlColors(context).error,
                  fontSize: 13,
                ),
              ),
            ],
            const SizedBox(height: 18),
            AppButton(
              label: 'Validar código',
              loading: _validando,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

/// Una casilla por dígito. Encima va un solo campo con el texto transparente:
/// el teclado, pegar el código y el lector de pantalla siguen funcionando igual.
class _CasillasCodigo extends StatelessWidget {
  const _CasillasCodigo({
    required this.controller,
    required this.conError,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool conError;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = controlColors(context);
    final palette = context.palette;
    return Center(
      child: SizedBox(
        width: 270,
        height: 64,
        child: Stack(
          children: [
            ExcludeSemantics(
              child: ValueListenableBuilder(
                valueListenable: controller,
                builder: (context, value, _) => Row(
                  spacing: 10,
                  children: [
                    for (var i = 0; i < 4; i++)
                      Expanded(
                        child: Container(
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: palette.background,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: conError
                                  ? colors.error
                                  : i == value.text.length
                                  ? colors.focus
                                  : colors.border,
                              width: conError || i == value.text.length
                                  ? 2
                                  : 1.5,
                            ),
                          ),
                          child: FittedBox(
                            child: Text(
                              i < value.text.length ? value.text[i] : '',
                              style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              child: TextField(
                controller: controller,
                autofocus: true,
                showCursor: false,
                expands: true,
                maxLines: null,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                style: const TextStyle(color: Colors.transparent),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
                onSubmitted: (_) => onSubmitted(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
