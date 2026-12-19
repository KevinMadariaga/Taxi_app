import 'package:flutter/widgets.dart';
import 'package:taxi_app/core/constants/canales_notificacion.dart';
import 'package:taxi_app/core/constants/solicitud_estado.dart';
import 'package:taxi_app/data/services/notifications/shown_requests_store.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/core/utils/moneda_format.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';
import 'package:taxi_app/data/services/live_arrival/live_arrival_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';

import 'trip_alerts_repository.dart';

class TripAlertsRepositoryLocal implements TripAlertsRepository {
  /// [saveLiveToken] guarda el token de la Live Activity en la solicitud,
  /// para que el servidor la actualice con la app dormida.
  TripAlertsRepositoryLocal({
    Future<void> Function(String tripId, String token)? saveLiveToken,
  }) {
    if (saveLiveToken == null) return;
    LiveArrivalService.instance.onToken = (tripId, token) =>
        _show(() => saveLiveToken(tripId, token));
  }

  Future<void> _show(Future<void> Function() action) async {
    try {
      await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'trip_alerts');
    }
  }

  @override
  Future<void> counteroffers(String requestId, List<double> fares) async {
    if (fares.isEmpty) return;
    final lowest = fares.reduce((a, b) => a < b ? a : b);
    final text = formatCurrency(lowest.round());
    await _show(
      () => LocalNotificationsService.instance.showNotification(
        // Misma clave que el push del backend: no se duplican.
        id: idNotificacionDe('contraoferta', requestId),
        title: fares.length == 1
            ? 'Contraoferta del conductor'
            : '${fares.length} contraofertas nuevas',
        body: fares.length == 1
            ? 'Te proponen un nuevo valor: \$$text'
            : 'La más baja: \$$text',
        push: AvisoPush('contraoferta', requestId),
      ),
    );
  }

  @override
  Future<void> driverAssigned(String requestId) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: 1001,
      title: 'Solicitud asignada',
      body: '¡Un conductor ha sido asignado a tu viaje!',
      push: AvisoPush(
        'trip_status_change',
        requestId,
        estado: SolicitudEstado.asignado,
      ),
    ),
  );

  @override
  Future<void> suggestNewOffer() => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: 1003,
      title: 'Seguimos buscando conductor',
      body:
          'Aún no hay conductor disponible. ¿Quieres cambiar tu oferta '
          'para conseguir uno más rápido?',
    ),
  );

  @override
  Future<void> cancelledForInactivity(String requestId) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: 1004,
      title: 'Búsqueda cancelada',
      body: 'Cancelamos tu solicitud automáticamente por inactividad.',
      push: AvisoPush(
        'trip_status_change',
        requestId,
        estado: SolicitudEstado.cancelado,
      ),
    ),
  );

  @override
  void searchCancelled(String requestId) =>
      PushService.searchCancelled(requestId);

  @override
  void screenOpened(String requestId) =>
      PushService.instance.tripScreenOpened(requestId);

  @override
  void screenClosed(String requestId) =>
      PushService.instance.tripScreenClosed(requestId);

  @override
  Future<void> chatMessage({
    required String tripId,
    required String userId,
    required String from,
    required String text,
    int count = 1,
  }) async {
    // Abierto desde la notificación hay dos chats del mismo viaje: el de la
    // pantalla de abajo no sabe que ya se está leyendo.
    if (PushService.instance.isChatOpen(tripId) &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    await _show(
      () => LocalNotificationsService.instance.showChatNotification(
        senderName: count > 1
            ? '\u{1F4AC} $count mensajes del $from'
            : '\u{1F4AC} Nuevo mensaje del $from',
        message: text,
        // Formato que lee `handleNotificationTap` (routing/) para abrir el
        // chat al tocar el aviso.
        payload: 'viaje_chat:$tripId:$userId:$from',
        push: AvisoPush('trip_chat_message', tripId),
      ),
    );
  }

  @override
  void chatOpened(String tripId) => PushService.instance.chatOpened(tripId);

  @override
  void chatClosed(String tripId) => PushService.instance.chatClosed(tripId);

  @override
  Future<void> tripProgress({
    required String tripId,
    required String title,
    required String body,
    required double progress,
    bool pickup = false,
  }) => _show(() async {
    final live = LiveArrivalService.instance;
    if (pickup &&
        await live.show(
          tripId: tripId,
          title: title,
          body: body,
          progress: progress,
        )) {
      return;
    }
    if (!pickup) await live.end();
    await LocalNotificationsService.instance.showTripProgress(
      title: title,
      body: body,
      progreso: (progress * 100).round(),
    );
  });

  @override
  Future<void> driverNearby(String tripId) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: 77701,
      title: 'Tu conductor está cerca',
      body: 'El conductor esta por llegar. ¡Prepárate para abordar!',
      push: AvisoPush('conductor_cerca', tripId),
    ),
  );

  @override
  Future<void> tripOngoing() => _show(
    () => LocalNotificationsService.instance.showNotification(
      // Fijo: uno por arranque dejaba una notificación más cada vez.
      id: idNotificacionDe('solicitud_activa'),
      title: 'Solicitud activa',
      body: 'Tienes una solicitud activa en curso.',
    ),
  );

  @override
  Future<void> tripFinished(String tripId, {required bool asDriver}) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: LocalNotificationsService.tripFinishedNotificationId,
      title: asDriver ? '🏁 Llegaste al destino' : '✅ El servicio ha terminado',
      body: asDriver
          ? 'Fin del servicio. ¡Buen trabajo!'
          : '¡Gracias por elegirnos! Esperamos verte pronto.',
      channelId: CanalesNotificacion.estadoViaje.id,
      // El resumen ya está en pantalla: solo avisa y se borra sola.
      dismissAfter: const Duration(seconds: 8),
      push: asDriver
          ? null
          : AvisoPush(
              'trip_status_change',
              tripId,
              estado: SolicitudEstado.completado,
            ),
    ),
  );

  @override
  Future<void> clearAll() => _show(() async {
    await LiveArrivalService.instance.end();
    await LocalNotificationsService.instance.cancelAll();
  });

  @override
  Future<void> paymentMethodChanged(String tripId, String method) => _show(
    () => LocalNotificationsService.instance.showTripNotification(
      title: '💳 Cambió el método de pago',
      body: 'El cliente actualizó su forma de pago a "$method".',
      push: AvisoPush('payment_method_change', tripId),
    ),
  );

  @override
  Future<void> clientOnTheWay(String tripId) => _show(
    () => LocalNotificationsService.instance.showTripNotification(
      title: 'Cliente en camino',
      body: 'El cliente va en camino, espera que llegue al vehículo.',
      push: AvisoPush(
        'trip_status_change',
        tripId,
        estado: SolicitudEstado.enCamino,
      ),
    ),
  );

  @override
  Future<void> clientNoResponse(String tripId) => _show(
    () => LocalNotificationsService.instance.showTripNotification(
      title: '⚠️ Sin respuesta del cliente',
      body: 'El cliente no contestó la validación, se cancelará el servicio.',
      push: AvisoPush(
        'trip_status_change',
        tripId,
        estado: SolicitudEstado.sinRespuesta,
      ),
    ),
  );

  @override
  Future<void> cancelledByClient(String tripId) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: idNotificacionDe('servicio_cancelado', tripId),
      title: 'Servicio cancelado',
      body: 'El cliente ha cancelado el servicio.',
      push: AvisoPush(
        'trip_status_change',
        tripId,
        estado: SolicitudEstado.cancelado,
      ),
    ),
  );

  @override
  Future<void> membershipActivated(String driverId) => _show(
    () => LocalNotificationsService.instance.showNotification(
      id: 'membresia_activada'.hashCode,
      title: '¡Membresía activada!',
      body:
          'Tu membresía de conductor está activa. ¡Ya puedes recibir '
          'solicitudes!',
      push: AvisoPush('membresia_activada', driverId),
    ),
  );

  @override
  Future<void> dismissIncomingRequests(Set<String> clientIds) async {
    if (clientIds.isEmpty) return;
    for (final id in clientIds) {
      await _show(
        () => LocalNotificationsService.instance.cancel(
          idNotificacionDe('nueva_solicitud', id),
          tag: claveNotificacion('nueva_solicitud', id),
        ),
      );
    }
    await ShownRequestsStore.forget(clientIds);
  }

  @override
  Future<void> dismissStaleIncomingRequests(
    Set<String> currentClientIds,
  ) async => dismissIncomingRequests(
    (await ShownRequestsStore.shown()).difference(currentClientIds),
  );
}
