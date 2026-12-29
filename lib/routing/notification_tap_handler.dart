import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:taxi_app/core/app_navigator.dart';
import 'package:taxi_app/core/constants/rutas_app.dart';
import 'package:taxi_app/data/repositories/session/session_repository.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/notifications/support_alerts_service.dart';
import 'package:taxi_app/ui/admin_inbox/widgets/admin_inbox_screen.dart';
import 'package:taxi_app/ui/app_update/widgets/mandatory_update_screen.dart';
import 'package:taxi_app/ui/driver_registration/widgets/driver_registration_screen.dart';
import 'package:taxi_app/ui/trip_chat/widgets/trip_chat_screen.dart';

/// Al tocar una notificación local abre su pantalla. Payload:
///   'admin_hub:N'       → AdminInboxScreen con pestaña N
///   'admin_conductores' → pop al root (AdminHomeScreen, con los pendientes)
///   'soporte_chat'      → SupportChatScreen (usuario)
///   'recarga_acreditada' → "Mis comisiones" del conductor
///   'identidad_*'       → como el push del mismo tipo (`handlePushTap`)
///   'viaje_chat:`viajeId`:`currentUserId`:`otherPartyLabel`' → TripChatScreen
///     del viaje (ver `TripAlertsRepositoryLocal.chatMessage`)
void handleNotificationTap(String? payload) {
  if (payload == null) return;
  final nav = _navigator();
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
    // Avisos viejos del modo anterior a la comisión (spec 001 RF-3).
    unawaited(_driverHomeUnlessOnTrip(nav));
  } else if (payload.startsWith('promo:')) {
    PushService.instance.openPromotion(payload.substring('promo:'.length));
  } else if (payload == 'soporte_chat') {
    _openSupportChat(nav);
  } else if (payload == 'recarga_acreditada') {
    _openWallet(nav);
  } else if (payload.startsWith('identidad_')) {
    // Mismo destino que el push tocado (spec 002).
    final [type, ...rest] = payload.split(':');
    handlePushTap({'type': type, 'rol': ?rest.firstOrNull});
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
  final nav = _navigator();
  if (nav == null) return;

  // Pestañas de `AdminInboxScreen`: 0 Reportes, 1 Mensajes, 2 Sugerencias.
  void openHub(int tab) =>
      nav.pushNamed(RutasApp.adminHub, arguments: {'initialTab': tab});

  // Los que no están (mensaje del viaje, cambio de estado, conductor cerca,
  // contraoferta) no navegan: la pantalla del viaje ya está abierta o la
  // restaura el arranque.
  switch (data['type']) {
    case 'solicitud_conductor' ||
        'nuevo_cliente' ||
        'solicitud_activacion' ||
        'solicitud_admin' ||
        'solicitud_sin_aceptar':
      // La raíz del admin, donde están el mapa y los pendientes.
      nav.popUntil((route) => route.isFirst);
    case 'nueva_solicitud':
      unawaited(_driverHomeUnlessOnTrip(nav));
    case 'promo':
      PushService.instance.openPromotion('${data['promocionId'] ?? ''}');
    case 'soporte_chat_respuesta':
      _openSupportChat(nav);
    case 'membresia_activada' || 'membresia_por_vencer':
      // Avisos viejos del modo anterior a la comisión (spec 001 RF-3).
      unawaited(_driverHomeUnlessOnTrip(nav));
    case 'recarga_acreditada':
      _openWallet(nav);
    case 'completar_conductor':
      unawaited(
        _pushUnlessOnTrip(nav, () => unawaited(openDriverRegistration(nav))),
      );
    case 'completar_fotos':
      unawaited(
        _pushUnlessOnTrip(nav, () => nav.pushNamed(RutasApp.validarIdentidad)),
      );
    // `completar_perfil` no navega: la app abre en esa pantalla.
    case 'identidad_rechazada' || 'identidad_desbloqueada':
      nav.pushNamed(RutasApp.validarIdentidad);
    case 'identidad_aprobada' ||
        'identidad_registro_aprobado' ||
        'identidad_registro_rechazado' ||
        'identidad_tarjeta_aprobada' ||
        'identidad_tarjeta_rechazada':
      // A la raíz: el inicio muestra el aviso del registro o de la tarjeta.
      unawaited(_driverHomeUnlessOnTrip(nav));
    case 'identidad_por_revisar':
      nav.pushNamed(
        RutasApp.adminIdentidad,
        arguments: data['rol'] == 'cliente' ? const {'clients': true} : null,
      );
    case 'reporte' || 'emergencia':
      openHub(0);
    case 'soporte_chat':
      openHub(1);
    case 'sugerencia':
      openHub(2);
  }
}

/// `null` con la actualización obligatoria abierta: un toque no puede
/// quitarla (`popUntil` no respeta su `PopScope`) ni taparla (spec 001 RF-74).
/// El toque se ignora.
NavigatorState? _navigator() =>
    MandatoryUpdateScreen.isOpen ? null : appNavigatorKey.currentState;

/// Se toca estando en "Mis comisiones" (al volver de pagar): apilar otra obligaba a
/// salir dos veces. Cierra solo lo suyo (movimientos, detalle), nunca un viaje.
void _openWallet(NavigatorState nav) {
  nav.popUntil(
    (route) => route.settings.name != RutasApp.saldoConductorDetalle,
  );
  Route<dynamic>? current;
  // No saca nada: es la forma de saber qué ruta está arriba.
  nav.popUntil((route) {
    current = route;
    return true;
  });
  if (current?.settings.name == RutasApp.saldoConductor) return;
  nav.pushNamed(RutasApp.saldoConductor);
}

/// Si ya está a la vista, no apila otro.
void _openSupportChat(NavigatorState nav) {
  if (SupportAlertsService.instance.isChatOpen) return;
  nav.pushNamed(RutasApp.soporteChat);
}

/// [push], salvo durante un viaje: taparía su pantalla.
Future<void> _pushUnlessOnTrip(NavigatorState nav, VoidCallback push) async {
  if (await nav.context.read<SessionRepository>().hasActiveTrip()) return;
  if (nav.mounted && !MandatoryUpdateScreen.isOpen) push();
}

/// A la lista de solicitudes, pero nunca durante un viaje: su pantalla está
/// encima del inicio y volver a la raíz sacaría al conductor de él.
Future<void> _driverHomeUnlessOnTrip(NavigatorState nav) async {
  if (await nav.context.read<SessionRepository>().hasActiveTrip()) return;
  if (nav.mounted && !MandatoryUpdateScreen.isOpen) {
    nav.popUntil((route) => route.isFirst);
  }
}
