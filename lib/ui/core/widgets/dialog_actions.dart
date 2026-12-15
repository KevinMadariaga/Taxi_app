import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/control_colors.dart';

/// Las dos acciones de un diálogo, lado a lado: salir a la izquierda y seguir
/// a la derecha. Va como único elemento de `AlertDialog.actions`.
class DialogActions extends StatelessWidget {
  const DialogActions({
    super.key,
    required this.action,
    required this.onAction,
    required this.onCancel,
    this.cancel = 'Cancelar',
    this.danger = false,
  });

  final String action;
  final String cancel;
  final VoidCallback onAction;
  final VoidCallback onCancel;

  /// La acción no se puede deshacer, o es una emergencia.
  final bool danger;

  static const _padding = EdgeInsets.symmetric(horizontal: 8);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: SizedBox(
            height: 48,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(padding: _padding),
              onPressed: onCancel,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(cancel)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: SizedBox(
            height: 48,
            child: ElevatedButton(
              style: (danger ? dangerButtonStyle : const ButtonStyle())
                  .copyWith(padding: const WidgetStatePropertyAll(_padding)),
              onPressed: onAction,
              child: FittedBox(fit: BoxFit.scaleDown, child: Text(action)),
            ),
          ),
        ),
      ],
    );
  }
}
