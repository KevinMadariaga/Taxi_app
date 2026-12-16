import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/app_button.dart';
import 'package:taxi_app/ui/core/widgets/chat_widgets.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/support_chat_view_model.dart';

/// Chat con el equipo de soporte, el mismo para cliente y conductor.
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key, this.isDriver});

  /// `null` (abierto desde una notificación) = se resuelve del perfil.
  final bool? isDriver;

  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  late final _vm = SupportChatViewModel(
    auth: context.read(),
    users: context.read(),
    chats: context.read(),
    isDriver: widget.isDriver,
  );
  final _text = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _vm.dispose();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _showError() => mostrarAvisoAdvertencia(
    context,
    titulo: 'No se pudo completar',
    mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
  );

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty) return;
    _text.clear();
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
    final result = await _vm.send(text);
    if (!mounted || result is Ok) return;
    // Que no pierda lo que escribió, sin pisar lo que ya esté escribiendo.
    if (_text.text.isEmpty) _text.text = text;
    _showError();
  }

  Future<void> _restart() async {
    await _vm.restart.execute();
    if (mounted && _vm.restart.error) _showError();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: 'Chat de soporte'),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => _vm.userId == null
              ? const Center(child: Text('Inicia sesión para usar el soporte.'))
              : Column(
                  children: [
                    Expanded(child: _messages(context)),
                    if (_vm.expired)
                      _Expired(
                        loading: _vm.restart.running,
                        onRestart: _restart,
                      )
                    else
                      ChatInput(controller: _text, onSend: _send),
                  ],
                ),
        ),
      ),
    ),
  );

  Widget _messages(BuildContext context) {
    if (_vm.broken) {
      return Center(
        child: SingleChildScrollView(
          child: LoadError(
            title: 'No pudimos abrir el chat',
            loading: false,
            onRetry: _vm.listen,
          ),
        ),
      );
    }
    if (_vm.loading) return const Center(child: CircularProgressIndicator());
    final messages = _vm.messages;
    if (messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Bienvenido al soporte.\nEscríbenos y te atenderemos pronto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: context.palette.textSecondary),
          ),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      // Anclada abajo: se abre en lo último y el teclado no lo esconde.
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[messages.length - 1 - index];
        return ChatBubble(
          key: ValueKey(message.id),
          message: message,
          mine: message.senderId == _vm.userId,
          senderName: 'Soporte',
        );
      },
    );
  }
}

class _Expired extends StatelessWidget {
  const _Expired({required this.loading, required this.onRestart});

  final bool loading;
  final VoidCallback onRestart;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 10,
          children: [
            Text(
              'Sesión finalizada por inactividad.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: palette.textSecondary),
            ),
            AppButton(
              label: 'Reiniciar conversación',
              leading: Icons.refresh_rounded,
              loading: loading,
              onPressed: onRestart,
            ),
          ],
        ),
      ),
    );
  }
}
