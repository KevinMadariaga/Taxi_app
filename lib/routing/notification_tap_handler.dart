import 'dart:async';

import 'package:flutter/material.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/services/fcm_service.dart';
import 'package:taxi_app/core/services/soporte_notification_service.dart';
import 'package:taxi_app/features/phone_auth/screens/admin_hub_screen.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

/// Al tocar una notificación local abre su pantalla. Payload:
///   'admin_hub:N'       → AdminHubScreen con pestaña N
///   'admin_conductores' → pop al root (AdminHomeScreen lista de conductores)
///   'soporte_chat'      → SupportChatScreen (usuario)
///   'viaje_chat:`viajeId`:`currentUserId`:`otherPartyLabel`' → TripChatScreen
///     del viaje (ver `TripAlertsRepositoryLocal.chatMessage`)
void handleNotificationTap(String? payload) {
  if (payload == null) return;
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;

  if (payload.startsWith('admin_hub:')) {
    final tab = int.tryParse(payload.split(':').last) ?? 0;
    nav.push(
      MaterialPageRoute(builder: (_) => AdminHubScreen(initialTab: tab)),
    );
  } else if (payload == 'admin_conductores') {
    // Lleva al admin a su pantalla principal (lista de conductores).
    nav.popUntil((route) => route.isFirst);
  } else if (payload.startsWith('nueva_solicitud:')) {
    // "Solicitud entrante" la dibuja la app (el push es data-only en Android
    // para poder retirarla), así que el tap NO pasa por `onMessageOpenedApp`
    // y llega acá. Sin esta rama, tocarla no hacía nada.
    unawaited(FcmService.instance.irAInicioConductorSiNoHayViajeActivo(nav));
  } else if (payload.startsWith('promo:')) {
    FcmService.instance.abrirPromocion(payload.substring('promo:'.length));
  } else if (payload == 'soporte_chat') {
    SoporteNotificationService.instance.abrirChat(nav);
  } else if (payload.startsWith('viaje_chat:')) {
    final parts = payload.split(':');
    if (parts.length < 4) return;
    final tripId = parts[1];
    final currentUserId = parts[2];
    final otherPartyLabel = parts[3];
    // Ya lo tiene abierto: otro encima obligaba a cerrarlo dos veces.
    if (FcmService.instance.chatAbierto(tripId)) return;
    nav.push(
      MaterialPageRoute(
        builder: (_) => TripChatScreen(
          tripId: tripId,
          currentUserId: currentUserId,
          otherPartyLabel: otherPartyLabel,
        ),
      ),
    );
  }
}
