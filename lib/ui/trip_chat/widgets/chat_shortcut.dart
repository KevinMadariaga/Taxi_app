import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_colores.dart';
import 'package:taxi_app/core/theme/app_palette.dart';
import 'package:taxi_app/core/theme/control_colors.dart';
import 'package:taxi_app/ui/trip_chat/view_models/trip_chat_view_model.dart';

/// Entrada al chat desde las hojas que tapan la pantalla del viaje (la espera
/// y el código): muestra el último mensaje sin leer y cuántos hay.
class ChatShortcut extends StatelessWidget {
  const ChatShortcut({super.key, required this.chat, required this.onTap});

  final TripChatViewModel chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final colors = controlColors(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListenableBuilder(
      listenable: chat,
      builder: (context, _) {
        final unread = chat.unreadCount;
        return Material(
          color: dark ? palette.grey200 : palette.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: unread > 0 ? colors.focus : colors.border,
              width: unread > 0 ? 2 : 1.5,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 20,
                      color: palette.textPrimary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        unread > 0
                            ? chat.lastUnread!.text
                            : 'Escribirle al ${chat.otherPartyLabel}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (unread > 0)
                      Container(
                        constraints: const BoxConstraints(minWidth: 24),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColores.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$unread',
                          textAlign: TextAlign.center,
                          semanticsLabel: '$unread sin leer',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColores.ink900,
                          ),
                        ),
                      )
                    else
                      Icon(
                        Icons.chevron_right_rounded,
                        color: palette.textSecondary,
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
