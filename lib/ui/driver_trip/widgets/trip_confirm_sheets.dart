import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';

/// Confirma la llegada antes de avisarle al cliente. `true` si confirmó.
Future<bool?> showArrivalSheet(BuildContext context) => _show(
  context,
  const _ConfirmSheet(
    icon: Icons.my_location_rounded,
    title: '¿Confirmas que llegaste al punto de recogida?',
    message: 'Se le avisará al cliente que ya estás esperándolo.',
    action: 'Sí, ya llegué',
  ),
);

/// Confirma antes de cerrar el viaje: no se puede deshacer, y desde unos
/// minutos antes de llegar ya se puede tocar.
Future<bool?> showFinishSheet(
  BuildContext context, {
  required double fare,
  required String method,
  double adjustment = 0,
}) {
  final how = method.trim();
  final note = penaltyNote(adjustment);
  return _show(
    context,
    _ConfirmSheet(
      icon: Icons.flag_rounded,
      title: '¿Terminar el viaje?',
      message: fare <= 0
          ? 'Confirma que ya llegaste al destino del cliente.'
          : 'Confirma que ya llegaste y cobra \$${formatCurrency(fare)}'
                '${how.isEmpty
                    ? ''
                    : how.toLowerCase() == 'efectivo'
                    ? ' en efectivo'
                    : ' por $how'}.'
                '${note == null ? '' : '\n$note.'}',
      action: 'Sí, terminar viaje',
    ),
  );
}

Future<bool?> _show(BuildContext context, Widget sheet) =>
    showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => sheet,
    );

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.icon,
    required this.title,
    required this.message,
    required this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final String action;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: palette.grey300,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            Icon(icon, color: palette.successText, size: 36),
            const SizedBox(height: 10),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: palette.textSecondary),
            ),
            const SizedBox(height: 18),
            AppButton(
              label: action,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Todavía no',
              secondary: true,
              height: 48,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
