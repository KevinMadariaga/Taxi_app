import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';
import 'package:taxi_app/ui/driver_activation/widgets/driver_activation_screen.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

/// Al tocar una notificación local abre su pantalla. Payload:
///   'admin_hub:N'       → AdminInboxScreen con pestaña N
///   'admin_conductores' → pop al root (AdminHomeScreen, con los pendientes)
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
      MaterialPageRoute(builder: (_) => AdminInboxScreen(initialTab: tab)),
    );
  } else if (payload == 'admin_conductores') {
    // Lleva al admin a su inicio, donde están los pendientes.
    nav.popUntil((route) => route.isFirst);
  } else if (payload.startsWith('nueva_solicitud:')) {
    // "Solicitud entrante" la dibuja la app (el push es data-only en Android
    // para poder retirarla), así que el tap NO pasa por `onMessageOpenedApp`
    // y llega acá. Sin esta rama, tocarla no hacía nada.
    unawaited(_driverHomeUnlessOnTrip(nav));
  } else if (payload == 'membresia_por_vencer') {
    unawaited(_activationUnlessOnTrip(nav));
  } else if (payload.startsWith('promo:')) {
    PushService.instance.openPromotion(payload.substring('promo:'.length));
  } else if (payload == 'soporte_chat') {
    _openSupportChat(nav);
  } else if (payload.startsWith('viaje_chat:')) {
    final parts = payload.split(':');
    if (parts.length < 4) return;
    final tripId = parts[1];
    final currentUserId = parts[2];
    final otherPartyLabel = parts[3];
    // Ya lo tiene abierto: otro encima obligaba a cerrarlo dos veces.
    if (PushService.instance.isChatOpen(tripId)) return;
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

/// Al tocar un aviso que dibujó el sistema (push con la app en segundo plano o
/// cerrada). [data] es el `data` del mensaje.
void handlePushTap(Map<String, dynamic> data) {
  final nav = appNavigatorKey.currentState;
  if (nav == null) return;

  // Pestañas de `AdminInboxScreen`: 0 Reportes, 1 Mensajes, 2 Sugerencias.
  void openHub(int tab) =>
      nav.pushNamed(RutasApp.adminHub, arguments: {'initialTab': tab});

  // Los que no están (mensaje del viaje, cambio de estado, conductor cerca,
  // contraoferta) no navegan: la pantalla del viaje ya está abierta o la
  // restaura el arranque.
  switch (data['type']) {
    case 'solicitud_conductor' || 'nuevo_cliente' || 'solicitud_activacion':
      // La raíz del admin, donde están los pendientes.
      nav.popUntil((route) => route.isFirst);
    case 'nueva_solicitud':
      unawaited(_driverHomeUnlessOnTrip(nav));
    case 'promo':
      PushService.instance.openPromotion('${data['promocionId'] ?? ''}');
    case 'soporte_chat_respuesta':
      _openSupportChat(nav);
    case 'membresia_activada':
      nav.pushNamedAndRemoveUntil(
        RutasApp.conductorInicio,
        (route) => false,
        arguments: {'mostrarBienvenida': true},
      );
    case 'membresia_por_vencer':
      unawaited(_activationUnlessOnTrip(nav));
    case 'reporte' || 'emergencia':
      openHub(0);
    case 'soporte_chat':
      openHub(1);
    case 'sugerencia':
      openHub(2);
  }
}

/// Si ya está a la vista, no apila otro.
void _openSupportChat(NavigatorState nav) {
  if (SupportAlertsService.instance.isChatOpen) return;
  nav.pushNamed(RutasApp.soporteChat);
}

/// A la lista de solicitudes, pero nunca durante un viaje: su pantalla está
/// encima del inicio y volver a la raíz sacaría al conductor de él.
Future<void> _driverHomeUnlessOnTrip(NavigatorState nav) async {
  if (await nav.context.read<SessionRepository>().hasActiveTrip()) return;
  if (nav.mounted) nav.popUntil((route) => route.isFirst);
}

/// A pagar la renovación, si no va en un viaje.
Future<void> _activationUnlessOnTrip(NavigatorState nav) async {
  if (await nav.context.read<SessionRepository>().hasActiveTrip()) return;
  if (!nav.mounted) return;
  nav.push(
    MaterialPageRoute<void>(builder: (_) => const DriverActivationScreen()),
  );
}
