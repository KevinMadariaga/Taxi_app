import 'package:flutter_test/flutter_test.dart';
import 'package:taxi_app/core/services/fcm_service.dart';
import 'package:taxi_app/core/services/notificacion_servicio.dart';
import 'package:taxi_app/core/utils/notificacion_clave.dart';

/// Para poder RETIRAR el aviso "Solicitud entrante" de la bandeja del
/// conductor, el id con el que se muestra tiene que ser el mismo con el que
/// se cancela. Qué avisos retirar lo prueba `driver_home_view_model_test`.
void main() {
  group('idNotificacionDeMensaje', () {
    test('usa el notifId que manda el backend', () {
      final id = idNotificacionDeMensaje({
        'notifId': '12345',
        'notifClave': 'nueva_solicitud_cliX',
        'type': 'nueva_solicitud',
        'solicitudId': 'sol1',
      });
      expect(id, 12345);
    });

    test('cae a la clave si no vino el id', () {
      final id = idNotificacionDeMensaje({
        'notifClave': 'nueva_solicitud_cliX',
        'type': 'nueva_solicitud',
        'solicitudId': 'sol1',
      });
      expect(id, idNotificacion('nueva_solicitud_cliX'));
    });

    test('cae a tipo+solicitud si tampoco vino la clave', () {
      final id = idNotificacionDeMensaje({
        'type': 'trip_status_change',
        'solicitudId': 'sol1',
      });
      expect(id, idNotificacionDe('trip_status_change', 'sol1'));
    });

    test('con un push sin nada reconocible cae al id del canal de viajes', () {
      expect(
        idNotificacionDeMensaje({'type': 'algo_raro'}),
        NotificacionesServicio.tripNotificationId,
      );
      expect(
        idNotificacionDeMensaje(const {}),
        NotificacionesServicio.tripNotificationId,
      );
    });

    test('el retiro borra la notificación que mostró el otro push', () {
      // Es el invariante del que depende todo: si divergen, la notificación
      // se muestra y nunca se puede borrar. El backend manda el `notifId` en
      // el push que la MUESTRA y recompone el retiro desde la clave que dejó
      // guardada, así que lo que hay que fijar es que la clave sola alcance
      // para reconstruir el mismo id.
      const clienteId = 'cliX';
      final clave = claveNotificacion('nueva_solicitud', clienteId);

      final mostrado = idNotificacionDeMensaje({
        'notifId': '${idNotificacion(clave)}',
        'notifClave': clave,
        'type': 'nueva_solicitud',
        'clienteId': clienteId,
      });
      // El retiro NO reenvía el id original: lo deriva de la clave.
      final retirado = idNotificacionDeMensaje({
        'notifClave': clave,
        'type': 'retirar_notificacion',
      });
      expect(retirado, mostrado);

      // Y la red de seguridad local, que no ve ningún push, llega al mismo id
      // partiendo solo del clienteId que trae la solicitud.
      expect(idNotificacionDe('nueva_solicitud', clienteId), mostrado);
    });

    test('el retiro de OTRO cliente no borra este aviso', () {
      final deA = idNotificacionDe('nueva_solicitud', 'cliA');
      final deB = idNotificacionDeMensaje({
        'notifClave': claveNotificacion('nueva_solicitud', 'cliB'),
        'type': 'retirar_notificacion',
      });
      expect(deA, isNot(deB));
    });
  });
}
