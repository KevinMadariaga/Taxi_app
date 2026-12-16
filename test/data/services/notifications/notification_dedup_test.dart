import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';
import 'package:taxi_app/data/services/notifications/shown_events_store.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('AvisoPush', () {
    test('local y push del mismo evento tienen la misma claveEvento', () {
      final local = AvisoPush('trip_status_change', 'sol1', estado: 'asignado');
      final push = AvisoPush.desdeDatos({
        'type': 'trip_status_change',
        'notifClave': claveNotificacion('trip_status_change', 'sol1'),
        'solicitudId': 'sol1',
        'estado': 'asignado',
      });
      expect(push.claveEvento, local.claveEvento);
      expect(push.esEventoUnico, isTrue);
    });

    test('cada estado del viaje es un evento distinto', () {
      expect(
        AvisoPush('trip_status_change', 's', estado: 'asignado').claveEvento,
        isNot(
          AvisoPush('trip_status_change', 's', estado: 'en ruta').claveEvento,
        ),
      );
    });

    test('chat y contraoferta se repiten: no son evento único', () {
      expect(AvisoPush('trip_chat_message', 's').esEventoUnico, isFalse);
      expect(AvisoPush('contraoferta', 's').esEventoUnico, isFalse);
    });
  });

  group('ShownEventsStore', () {
    test('el primero reclama; el segundo se descarta', () async {
      expect(await ShownEventsStore.claim('e1'), isTrue);
      expect(await ShownEventsStore.claim('e1'), isFalse);
      expect(await ShownEventsStore.claim('e2'), isTrue);
    });

    test('pasada la ventana se puede volver a avisar', () async {
      final t0 = DateTime(2026, 9, 29, 12);
      expect(await ShownEventsStore.claim('e', now: t0), isTrue);
      expect(
        await ShownEventsStore.claim(
          'e',
          now: t0.add(ShownEventsStore.window + const Duration(seconds: 1)),
        ),
        isTrue,
      );
    });
  });

  group('LocalNotificationsService.shouldShow', () {
    final asignado = AvisoPush('trip_status_change', 's', estado: 'asignado');

    test(
      'aviso local en background: lo cubre el push, no se muestra',
      () async {
        expect(
          await LocalNotificationsService.shouldShow(
            asignado,
            fromPush: false,
            inForeground: false,
          ),
          isFalse,
        );
      },
    );

    test(
      'si llega primero el push, el local del mismo evento no sale',
      () async {
        expect(
          await LocalNotificationsService.shouldShow(
            asignado,
            fromPush: true,
            inForeground: false,
          ),
          isTrue,
        );
        expect(
          await LocalNotificationsService.shouldShow(
            asignado,
            fromPush: false,
            inForeground: true,
          ),
          isFalse,
        );
      },
    );

    test(
      'si llega primero el local, el push del mismo evento no sale',
      () async {
        expect(
          await LocalNotificationsService.shouldShow(
            asignado,
            fromPush: false,
            inForeground: true,
          ),
          isTrue,
        );
        expect(
          await LocalNotificationsService.shouldShow(
            asignado,
            fromPush: true,
            inForeground: true,
          ),
          isFalse,
        );
      },
    );

    test('sin push gemelo se muestra siempre', () async {
      expect(
        await LocalNotificationsService.shouldShow(
          null,
          fromPush: false,
          inForeground: false,
        ),
        isTrue,
      );
    });

    test('mensajes de chat seguidos avisan todos en primer plano', () async {
      final chat = AvisoPush('trip_chat_message', 's');
      for (var i = 0; i < 2; i++) {
        expect(
          await LocalNotificationsService.shouldShow(
            chat,
            fromPush: false,
            inForeground: true,
          ),
          isTrue,
        );
      }
    });
  });

  test('solo la búsqueda que canceló el cliente se borra sola', () {
    Map<String, dynamic> push(String id, String estado) => {
      'type': 'trip_status_change',
      'solicitudId': id,
      'estado': estado,
    };
    PushService.searchCancelled('propia');

    expect(
      PushService.isOwnCancelledSearch(push('propia', 'cancelado')),
      isTrue,
    );
    expect(
      PushService.isOwnCancelledSearch(push('propia', 'asignado')),
      isFalse,
    );
    // La canceló el conductor: ese aviso se queda hasta que lo lean.
    expect(
      PushService.isOwnCancelledSearch(push('otra', 'cancelado')),
      isFalse,
    );
  });
}
