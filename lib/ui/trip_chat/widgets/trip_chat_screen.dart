import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/chat_message.dart';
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
                              return _Bubble(
                                key: ValueKey(message.id),
                                message: message,
                                mine: message.senderId == widget.currentUserId,
                              );
                            },
                          ),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    color: context.palette.surface,
                    border: Border(
                      top: BorderSide(color: context.palette.borderSubtle),
                    ),
                  ),
                  child: SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              // Crece con el mensaje (hasta 5 líneas) para leerlo completo.
                              minLines: 1,
                              maxLines: 5,
                              // Con el teclado de varias líneas, la tecla de
                              // enviar se vuelve un salto de línea.
                              keyboardType: TextInputType.text,
                              textInputAction: TextInputAction.send,
                              // Sin `onSubmitted`: ese cierra el teclado con
                              // cada mensaje.
                              onEditingComplete: _send,
                              textCapitalization: TextCapitalization.sentences,
                              style: TextStyle(
                                color: context.palette.textPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Escribe un mensaje...',
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            tooltip: 'Enviar',
                            onPressed: _send,
                            style: IconButton.styleFrom(
                              backgroundColor: controlColors(context).primary,
                              foregroundColor: AppColores.primary,
                              side: BorderSide(
                                color: controlColors(context).primaryBorder,
                                width: 2,
                              ),
                            ),
                            icon: const Icon(Icons.send_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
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

/// Burbuja de mensaje. La propia va sobre el ámbar de marca, así que su texto
/// y sus íconos son oscuros fijos (`colorContenidoSobre`): con
/// `palette.textPrimary`, en modo oscuro el texto casi blanco quedaba en
/// 1.65:1 sobre el ámbar. La ajena usa la paleta del tema.
class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  /// Azul de "leído" oscurecido para que se distinga sobre el ámbar (4.4:1;
  /// el azul de marca queda en 3.1:1).
  static const _readBlue = Color(0xFF0B4F9C);

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final background = mine ? AppColores.primary : palette.grey200;
    final textColor = mine
        ? colorContenidoSobre(AppColores.primary)
        : palette.textPrimary;
    final metaColor = mine ? AppColores.ink700 : palette.textSecondary;
    final sentAt = message.sentAt;
    final read = mine && message.readByOther;

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          // En tablet la columna mide 640: el ancho de la pantalla no sirve.
          maxWidth: math.min(MediaQuery.sizeOf(context).width, 640) * 0.78,
        ),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(mine ? 16 : 4),
              bottomRight: Radius.circular(mine ? 4 : 16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                message.text,
                style: TextStyle(color: textColor, fontSize: 15),
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (sentAt != null)
                    Text(
                      '${sentAt.hour.toString().padLeft(2, '0')}:'
                      '${sentAt.minute.toString().padLeft(2, '0')}',
                      style: TextStyle(color: metaColor, fontSize: 11),
                    ),
                  if (mine) ...[
                    const SizedBox(width: 4),
                    Icon(
                      sentAt == null
                          ? Icons.schedule_rounded
                          : (read ? Icons.done_all : Icons.done),
                      semanticLabel: sentAt == null
                          ? 'Enviando'
                          : (read ? 'Leído' : 'Enviado'),
                      size: 15,
                      color: read ? _readBlue : metaColor,
                    ),
                  ],
                ],
              ),
            ],
          ),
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
