import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/chat_widgets.dart';
import 'package:taxi_app/ui/core/widgets/load_error.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

import '../view_models/admin_chat_view_model.dart';

/// Responder a un usuario desde soporte.
class AdminChatScreen extends StatefulWidget {
  const AdminChatScreen({
    super.key,
    required this.userId,
    required this.userName,
  });

  final String userId;
  final String userName;

  @override
  State<AdminChatScreen> createState() => _AdminChatScreenState();
}

class _AdminChatScreenState extends State<AdminChatScreen> {
  late final _vm = AdminChatViewModel(
    userId: widget.userId,
    chats: context.read(),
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
    final result = await _vm.reply(text);
    if (!mounted || result is Ok) return;
    if (_text.text.isEmpty) _text.text = text;
    mostrarAvisoAdvertencia(
      context,
      titulo: 'No se pudo enviar',
      mensaje: 'Revisa tu conexión e inténtalo de nuevo.',
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    appBar: appBarNeutra(context, titulo: widget.userName),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: ListenableBuilder(
          listenable: _vm,
          builder: (context, _) => Column(
            children: [
              Expanded(child: _messages(context)),
              if (_vm.userIdle) _IdleNotice(name: widget.userName),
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
    final messages = _vm.messages;
    if (messages == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (messages.isEmpty) {
      return Center(
        child: Text(
          'Sin mensajes aún.',
          style: TextStyle(color: context.palette.textSecondary),
        ),
      );
    }
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[messages.length - 1 - index];
        return ChatBubble(
          key: ValueKey(message.id),
          message: message,
          mine: message.senderId != widget.userId,
          senderName: widget.userName,
        );
      },
    );
  }
}

class _IdleNotice extends StatelessWidget {
  const _IdleNotice({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    color: AppColores.warning.withValues(alpha: 0.15),
    child: Row(
      spacing: 8,
      children: [
        Icon(
          Icons.access_time_rounded,
          size: 18,
          color: context.palette.textPrimary,
        ),
        Expanded(
          child: Text(
            '$name no ha escrito en más de '
            '${AdminChatViewModel.idleLimit.inMinutes} minutos.',
            style: TextStyle(fontSize: 13, color: context.palette.textPrimary),
          ),
        ),
      ],
    ),
  );
}
