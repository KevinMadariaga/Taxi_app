import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/ui/core/widgets/chat_widgets.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';
import 'package:taxi_app/utils/result.dart';
import 'package:taxi_app/widgets/ajustes_ui.dart';

/// Chat del viaje, el mismo para el cliente y el conductor.
class TripChatScreen extends StatefulWidget {
  const TripChatScreen({
    super.key,
    required this.tripId,
    required this.currentUserId,
    required this.otherPartyLabel,
    this.viewModel,
  });

  final String tripId;
  final String currentUserId;
  final String otherPartyLabel;

  /// El del viaje abierto, que es su dueño. `null` al entrar desde la
  /// notificación: la pantalla crea y cierra el suyo.
  final TripChatViewModel? viewModel;

  @override
  State<TripChatScreen> createState() => _TripChatScreenState();
}

class _TripChatScreenState extends State<TripChatScreen>
    with WidgetsBindingObserver {
  late final TripChatViewModel _vm;
  bool _opened = false;

  late final TextEditingController _textController = TextEditingController(
    text: _vm.draft,
  );
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _vm =
        widget.viewModel ??
        (TripChatViewModel(
          tripId: widget.tripId,
          currentUserId: widget.currentUserId,
          otherPartyLabel: widget.otherPartyLabel,
          chats: context.read(),
          alerts: context.read(),
        )..init());

    // Tras el primer cuadro: marcar como leídos notifica a la pantalla de
    // abajo, que no se puede reconstruir a mitad de este.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _opened = true;
      _vm.screenOpened();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) _vm.paused();
    if (state == AppLifecycleState.resumed) _vm.resumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_opened) _vm.screenClosed();
    _vm.draft = _textController.text;
    if (widget.viewModel == null) _vm.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    _textController.clear();
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
    final result = await _vm.send(text);
    if (!mounted) return;
    if (result case Error(:final error)) {
      // Se devuelve el texto para reintentar, sin pisar lo que ya escribe.
      if (_textController.text.isEmpty) _textController.text = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo enviar el mensaje. $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Cierra el teclado ANTES de salir para no romper la vista al volver.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        FocusScope.of(context).unfocus();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: context.palette.background,
        appBar: appBarNeutra(context, titulo: 'Chat en tiempo real'),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Expanded(
                  child: ListenableBuilder(
                    listenable: _vm,
                    builder: (context, _) => _vm.messages.isEmpty
                        ? _EmptyChat(otherPartyLabel: widget.otherPartyLabel)
                        : ListView.builder(
                            controller: _scrollController,
                            // Anclada abajo: se abre en lo último, y ni el
                            // teclado ni un mensaje nuevo lo esconden.
                            reverse: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: _vm.messages.length,
                            itemBuilder: (context, index) {
                              final message =
                                  _vm.messages[_vm.messages.length - 1 - index];
                              return ChatBubble(
                                key: ValueKey(message.id),
                                message: message,
                                mine: message.senderId == widget.currentUserId,
                              );
                            },
                          ),
                  ),
                ),
                ChatInput(controller: _textController, onSend: _send),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Abre el chat desde la pantalla del viaje o desde una de sus hojas.
mixin TripChatHost<T extends StatefulWidget> on State<T> {
  Route<void>? _chatRoute;

  void openTripChat(TripChatViewModel chat) {
    final navigator = Navigator.of(context, rootNavigator: true);
    // La hoja de la espera pudo salir encima del chat: se trae al frente en
    // vez de dejar dos.
    final previous = _chatRoute;
    if (previous != null && previous.isActive) navigator.removeRoute(previous);
    navigator.push(
      _chatRoute = MaterialPageRoute<void>(
        builder: (_) => TripChatScreen(
          tripId: chat.tripId,
          currentUserId: chat.currentUserId,
          otherPartyLabel: chat.otherPartyLabel,
          viewModel: chat,
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.otherPartyLabel});

  final String otherPartyLabel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 40,
              color: palette.textSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              'Aún no hay mensajes.\nEscríbele al $otherPartyLabel.',
              textAlign: TextAlign.center,
              style: TextStyle(color: palette.textSecondary, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}
