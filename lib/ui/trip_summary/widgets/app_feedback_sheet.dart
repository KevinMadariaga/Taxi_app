import 'package:flutter/material.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

import 'star_rating.dart';

/// "¿Qué opinas de Ride?", al salir del resumen de algunos viajes.
Future<void> showAppFeedbackSheet(
  BuildContext context,
  Command1<void, ({int stars, String message})> send,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: context.palette.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
  ),
  builder: (_) => _AppFeedbackSheet(send),
);

class _AppFeedbackSheet extends StatefulWidget {
  const _AppFeedbackSheet(this.send);

  final Command1<void, ({int stars, String message})> send;

  @override
  State<_AppFeedbackSheet> createState() => _AppFeedbackSheetState();
}

class _AppFeedbackSheetState extends State<_AppFeedbackSheet> {
  final _message = TextEditingController();
  int _stars = 0;

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    await widget.send.execute((stars: _stars, message: _message.text.trim()));
    if (mounted && widget.send.completed) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: ListenableBuilder(
            listenable: Listenable.merge([widget.send, _message]),
            builder: (context, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.grey300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  '¿Qué opinas de Ride?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: palette.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Tu opinión nos ayuda a mejorar el servicio.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: palette.textSecondary),
                ),
                const SizedBox(height: 16),
                StarRating(
                  stars: _stars,
                  onChanged: (value) => setState(() => _stars = value),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _message,
                  minLines: 2,
                  maxLines: 8,
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Sugerencia o comentario (opcional)',
                  ),
                ),
                if (widget.send.result case Error(:final error))
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: controlColors(context).error,
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                AppButton(
                  label: 'Enviar opinión',
                  loading: widget.send.running,
                  onPressed: _stars == 0 && _message.text.trim().isEmpty
                      ? null
                      : _send,
                ),
                const SizedBox(height: 4),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Omitir'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
