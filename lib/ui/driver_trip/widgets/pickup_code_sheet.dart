import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:taxi_app/domain/models/pickup_code.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/result.dart';

/// Pide el código de 4 dígitos que el cliente ve en su pantalla. `true` si se
/// validó; `null` si el conductor cerró la hoja.
Future<bool?> showPickupCodeSheet(
  BuildContext context, {
  required Future<Result<PickupCodeResult>> Function(String code) onValidate,
  required Widget chat,
}) => showModalBottomSheet<bool>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  barrierColor: Colors.black.withValues(alpha: 0.32),
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _PickupCodeSheet(onValidate: onValidate, chat: chat),
);

class _PickupCodeSheet extends StatefulWidget {
  const _PickupCodeSheet({required this.onValidate, required this.chat});

  final Future<Result<PickupCodeResult>> Function(String code) onValidate;

  /// Si el cliente se demora o no encuentra el código, escribe por aquí.
  final Widget chat;

  @override
  State<_PickupCodeSheet> createState() => _PickupCodeSheetState();
}

class _PickupCodeSheetState extends State<_PickupCodeSheet> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  String? _error;
  bool _validating = false;

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // "Listo" en el teclado también entra acá: sin esto, una validación en
    // vuelo lanzaba otra.
    if (_validating) return;
    final code = _controller.text;
    if (code.length != 4) {
      setState(() => _error = 'Ingresa los 4 dígitos.');
      _focusNode.requestFocus();
      return;
    }
    setState(() {
      _validating = true;
      _error = null;
    });

    final String? error;
    switch (await widget.onValidate(code)) {
      case Ok(value: PickupCodeResult.correct):
        if (mounted) Navigator.of(context).pop(true);
        return;
      case Ok(value: PickupCodeResult.incorrect):
        error = 'Código incorrecto, verifica con el cliente.';
        // Vacío para escribirlo de nuevo, sin borrar dígito por dígito.
        if (mounted) _controller.clear();
      case Ok(value: PickupCodeResult.notGenerated):
        error = 'Todavía no se generó un código para este viaje.';
      case Ok(value: PickupCodeResult.inProgress):
        // Intento duplicado: la validación en vuelo ya va a resolver.
        error = null;
      case Error():
        error = 'No se pudo validar. Revisa tu conexión e intenta de nuevo.';
    }
    if (!mounted) return;
    setState(() {
      _validating = false;
      _error = error;
    });
    _focusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final error = _error;

    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              16 +
                  (keyboard > 0 ? 0 : MediaQuery.viewPaddingOf(context).bottom),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Código de verificación',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Pídele los 4 dígitos que ve en su pantalla.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, color: palette.textSecondary),
                ),
                const SizedBox(height: 18),
                _CodeBoxes(
                  controller: _controller,
                  focusNode: _focusNode,
                  hasError: error != null,
                  onChanged: () {
                    if (_error != null) setState(() => _error = null);
                  },
                  onSubmitted: _submit,
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Semantics(
                    liveRegion: true,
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
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                AppButton(
                  label: 'Validar código',
                  loading: _validating,
                  onPressed: _submit,
                ),
                const SizedBox(height: 10),
                widget.chat,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Una casilla por dígito. Encima va un solo campo con el texto transparente:
/// el teclado, pegar el código y el lector de pantalla siguen funcionando.
class _CodeBoxes extends StatelessWidget {
  const _CodeBoxes({
    required this.controller,
    required this.focusNode,
    required this.hasError,
    required this.onChanged,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool hasError;
  final VoidCallback onChanged;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final colors = controlColors(context);
    final palette = context.palette;

    Widget box(String text, {required bool active}) => Container(
      width: 60,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasError
              ? colors.error
              : active
              ? colors.focus
              : colors.border,
          width: hasError || active ? 2 : 1.5,
        ),
        boxShadow: [
          if (active && !hasError)
            BoxShadow(
              color: AppColores.primary.withValues(alpha: 0.3),
              spreadRadius: 4,
            ),
        ],
      ),
      child: FittedBox(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: palette.textPrimary,
          ),
        ),
      ),
    );

    return Center(
      child: SizedBox(
        width: 270,
        height: 64,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ExcludeSemantics(
              child: ListenableBuilder(
                listenable: Listenable.merge([controller, focusNode]),
                builder: (context, _) {
                  final code = controller.text;
                  return Row(
                    spacing: 10,
                    children: [
                      for (var i = 0; i < 4; i++)
                        box(
                          i < code.length ? code[i] : '',
                          active: focusNode.hasFocus && i == code.length,
                        ),
                    ],
                  );
                },
              ),
            ),
            Positioned.fill(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                autofocus: true,
                showCursor: false,
                expands: true,
                maxLines: null,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                // Deja a la vista también el botón de abajo.
                scrollPadding: const EdgeInsets.only(bottom: 96),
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
                onChanged: (_) => onChanged(),
                onSubmitted: (_) => onSubmitted(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
