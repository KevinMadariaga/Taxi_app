import 'package:flutter/material.dart';
import 'package:taxi_app/core/helpers/map_helper.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/penalty_notice.dart';
import 'package:taxi_app/ui/core/widgets/reason_tile.dart';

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

/// Confirma antes de cerrar el viaje en el destino: no se puede deshacer.
Future<bool?> showFinishSheet(
  BuildContext context, {
  required double fare,
  required String method,
  double adjustment = 0,
}) => _show(
  context,
  _ConfirmSheet(
    icon: Icons.flag_rounded,
    title: '¿Terminar el viaje?',
    message: fare <= 0
        ? 'Confirma que ya llegaste al destino del cliente.'
        : 'Confirma que ya llegaste y cobra '
              '${_charge(fare, method, adjustment)}',
    action: 'Sí, terminar viaje',
  ),
);

/// "$11.000 en efectivo." y, si hay, la nota de la penalización.
String _charge(double fare, String method, double adjustment) {
  final how = method.trim();
  final note = penaltyNote(adjustment);
  return '\$${formatCurrency(fare)}'
      '${how.isEmpty
          ? ''
          : how.toLowerCase() == 'efectivo'
          ? ' en efectivo'
          : ' por $how'}.'
      '${note == null ? '' : '\n$note.'}';
}

/// Motivos de terminar lejos del destino. Se guardan tal cual en la solicitud.
const finishElsewhereReasons = [
  'El cliente pidió bajarse antes',
  'El cliente cambió el destino',
  'No se puede llegar hasta el destino',
  'El destino está mal en el mapa',
  _otherReason,
];
const _otherReason = 'Otro motivo';

/// Termina lejos del destino, a [meters] (`null` si no se pudo medir): pide por
/// qué. Devuelve el motivo; `null` si no terminó.
Future<String?> showFinishElsewhereSheet(
  BuildContext context, {
  required double? meters,
  required double fare,
  required String method,
  double adjustment = 0,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _FinishElsewhereSheet(
    message: [
      meters == null
          ? 'No pudimos medir a qué distancia estás del destino.'
          : 'Estás a ${MapHelper.formatDistanceMeters(meters)} del destino.',
      if (fare > 0) 'Cobra ${_charge(fare, method, adjustment)}',
    ].join('\n'),
  ),
);

class _FinishElsewhereSheet extends StatefulWidget {
  const _FinishElsewhereSheet({required this.message});

  final String message;

  @override
  State<_FinishElsewhereSheet> createState() => _FinishElsewhereSheetState();
}

class _FinishElsewhereSheetState extends State<_FinishElsewhereSheet> {
  final _other = TextEditingController();
  String? _selected;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  /// Lo que se guarda; `null` si falta elegir o escribirlo.
  String? get _reason {
    if (_selected != _otherReason) return _selected;
    final text = _other.text.trim();
    return text.isEmpty ? null : text;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final reason = _reason;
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
                  '¿Por qué terminas aquí?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 19,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: palette.textSecondary),
                ),
                const SizedBox(height: 16),
                for (final option in finishElsewhereReasons) ...[
                  ReasonTile(
                    text: option,
                    selected: option == _selected,
                    onTap: () => setState(() => _selected = option),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_selected == _otherReason) ...[
                  Text(
                    'Escribe el motivo',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _other,
                    maxLength: 200,
                    minLines: 1,
                    maxLines: 3,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
                // Con el teclado abierto se sigue con "Listo".
                if (keyboard == 0) ...[
                  const SizedBox(height: 8),
                  AppButton(
                    label: 'Terminar viaje',
                    onPressed: reason == null
                        ? null
                        : () => Navigator.of(context).pop(reason),
                  ),
                  const SizedBox(height: 10),
                  AppButton(
                    label: 'Todavía no',
                    secondary: true,
                    height: 48,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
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
