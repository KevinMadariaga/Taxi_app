import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/domain/models/chat_message.dart';

/// Burbuja de mensaje. La propia va sobre el ámbar de marca, así que su texto
/// y sus íconos son oscuros fijos (`colorContenidoSobre`): con
/// `palette.textPrimary`, en modo oscuro el texto casi blanco quedaba en
/// 1.65:1 sobre el ámbar. La ajena usa la paleta del tema.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.message,
    required this.mine,
    this.senderName,
  });

  final ChatMessage message;
  final bool mine;

  /// Quién escribe, encima del mensaje ajeno.
  final String? senderName;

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
              if (senderName case final name? when !mine)
                Text(
                  name,
                  style: TextStyle(
                    color: metaColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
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

/// Cuadro para escribir con el botón de enviar: chat del viaje y de soporte.
class ChatInput extends StatelessWidget {
  const ChatInput({super.key, required this.controller, required this.onSend});

  final TextEditingController controller;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.palette.surface,
        border: Border(top: BorderSide(color: context.palette.borderSubtle)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  // Crece con el mensaje (hasta 5 líneas) para leerlo completo.
                  minLines: 1,
                  maxLines: 5,
                  // Con el teclado de varias líneas, la tecla de
                  // enviar se vuelve un salto de línea.
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.send,
                  // Sin `onSubmitted`: ese cierra el teclado con
                  // cada mensaje.
                  onEditingComplete: onSend,
                  textCapitalization: TextCapitalization.sentences,
                  style: TextStyle(color: context.palette.textPrimary),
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
                onPressed: onSend,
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
    );
  }
}
