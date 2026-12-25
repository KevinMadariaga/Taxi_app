import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/domain/models/promotion.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/dialog_actions.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/admin_message_view_model.dart';
import 'message_recipients_screen.dart';

/// El administrador escribe un mensaje y elige a quién le llega como
/// notificación, aunque tenga la app cerrada.
class AdminMessageScreen extends StatefulWidget {
  const AdminMessageScreen({super.key});

  @override
  State<AdminMessageScreen> createState() => _AdminMessageScreenState();
}

class _AdminMessageScreenState extends State<AdminMessageScreen> {
  late final _vm = AdminMessageViewModel(
    promotions: context.read(),
    users: context.read(),
  );
  final _title = TextEditingController();
  final _body = TextEditingController();

  /// Lo que falta, tras intentar enviar.
  String? _missing;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _vm.dispose();
    super.dispose();
  }

  void _clearMissing() {
    if (_missing != null) setState(() => _missing = null);
  }

  Future<void> _choose() async {
    _clearMissing();
    _vm.setAudience(null);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MessageRecipientsScreen(vm: _vm)),
    );
  }

  String get _recipients => switch (_vm.audience) {
    PromotionAudience.clients => 'todos los clientes',
    PromotionAudience.drivers => 'todos los conductores',
    PromotionAudience.everyone => 'todos los clientes y conductores',
    null => _vm.chosenCount == 1 ? '1 usuario' : '${_vm.chosenCount} usuarios',
  };

  Future<void> _send() async {
    FocusScope.of(context).unfocus();
    final missing = _vm.missing(_title.text, _body.text);
    setState(() => _missing = missing);
    if (missing != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('¿Enviar el mensaje?', textAlign: TextAlign.center),
        content: Text(
          'Le llegará a $_recipients. No se puede deshacer.',
          textAlign: TextAlign.center,
        ),
        actions: [
          DialogActions(
            action: 'Enviar',
            onCancel: () => Navigator.of(ctx).pop(false),
            onAction: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final chosen = _vm.chosenCount;
    await _vm.send.execute((title: _title.text, body: _body.text));
    if (!mounted) return;
    if (_vm.send.result case Ok(value: final reached)) {
      _title.clear();
      _body.clear();
      _vm.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            reached == null || reached == chosen
                ? 'Mensaje enviado.'
                : 'Enviado a $reached de $chosen. Los demás no reciben '
                      'notificaciones.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Enviar mensaje'),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _content(context),
        ),
      ),
    ),
  );

  Widget _content(BuildContext context) {
    final palette = context.palette;
    final busy = _vm.send.running;
    final error = _missing ?? _vm.error;
    final heading = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      color: palette.textPrimary,
    );
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        24 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Les llega como notificación, aunque tengan la app cerrada.',
            style: TextStyle(color: palette.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 18),
          Text('Título', style: heading),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            maxLength: 80,
            enabled: !busy,
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _clearMissing(),
            decoration: const InputDecoration(hintText: '¿Vas de fiesta?'),
          ),
          const SizedBox(height: 8),
          Text('Mensaje', style: heading),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            maxLength: 300,
            minLines: 3,
            maxLines: null,
            enabled: !busy,
            keyboardType: TextInputType.text,
            textInputAction: TextInputAction.done,
            textCapitalization: TextCapitalization.sentences,
            onChanged: (_) => _clearMissing(),
            decoration: const InputDecoration(
              hintText: 'No olvides usar Ride para volver a casa.',
            ),
          ),
          const SizedBox(height: 8),
          Text('¿A quién le llega?', style: heading),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, label) in const [
                (PromotionAudience.clients, 'Clientes'),
                (PromotionAudience.drivers, 'Conductores'),
                (PromotionAudience.everyone, 'Todos'),
              ])
                ChipSeleccion(
                  texto: label,
                  seleccionado: _vm.audience == value,
                  onSeleccionar: busy
                      ? null
                      : () {
                          _clearMissing();
                          _vm.setAudience(value);
                        },
                ),
              ChipSeleccion(
                texto: _vm.chosenCount == 0
                    ? 'Elegir usuarios'
                    : 'Elegidos: ${_vm.chosenCount}',
                seleccionado: _vm.audience == null,
                onSeleccionar: busy ? null : _choose,
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: palette.errorText,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 22),
          AppButton(
            label: 'Enviar mensaje',
            leading: Icons.send_rounded,
            loading: busy,
            onPressed: _send,
          ),
        ],
      ),
    );
  }
}
