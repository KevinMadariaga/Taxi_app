import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/notifications/notification_inbox_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> guardar(String id, {String type = 'reporte'}) =>
      NotificationInboxService.save(
        id: id,
        title: 'Título $id',
        body: 'Cuerpo',
        type: type,
      );

  test(
    'cuenta no leídas, no duplica el mismo mensaje y marca leídas',
    () async {
      final bandeja = NotificationInboxService.instance;
      await guardar('a');
      await guardar('b');
      await guardar('a'); // mismo push visto al llegar y al tocarlo
      await bandeja.load();
      expect(bandeja.items.value.map((a) => a.id), ['b', 'a']);
      expect(bandeja.unread, 2);

      await bandeja.markAllRead();
      await bandeja.load();
      expect(bandeja.unread, 0);
    },
  );

  test('ignora retiros y avisos vacíos; guarda como máximo 50', () async {
    final bandeja = NotificationInboxService.instance;
    await guardar('r', type: 'retirar_notificacion');
    await NotificationInboxService.save(
      id: 'v',
      title: ' ',
      body: '',
      type: 'reporte',
    );
    for (var i = 0; i < 55; i++) {
      await guardar('$i');
    }
    await bandeja.load();
    expect(bandeja.items.value.length, 50);
    expect(bandeja.items.value.first.id, '54');
    expect(bandeja.items.value.any((a) => a.id == 'r' || a.id == 'v'), false);
  });

  test(
    'guarda soporte, reportes, registro sin terminar y decisiones de identidad; '
    'lo que publica el administrador no',
    () async {
      final bandeja = NotificationInboxService.instance;
      for (final type in [
        'nueva_solicitud',
        'trip_status_change',
        'trip_chat_message',
        'conductor_cerca',
        'membresia_activada',
        'identidad_por_revisar',
        'promo',
      ]) {
        await guardar(type, type: type);
      }
      for (final type in [
        'soporte_chat_respuesta',
        'soporte_chat',
        'reporte',
        'viaje_cancelado',
        'completar_perfil',
        'completar_conductor',
        'completar_fotos',
        'identidad_aprobada',
        'identidad_rechazada',
        'identidad_registro_aprobado',
        'identidad_registro_rechazado',
      ]) {
        await guardar(type, type: type);
      }
      await bandeja.load();
      expect(bandeja.items.value.map((a) => a.type).toSet(), {
        'soporte_chat_respuesta',
        'soporte_chat',
        'reporte',
        'viaje_cancelado',
        'completar_perfil',
        'completar_conductor',
        'completar_fotos',
        'identidad_aprobada',
        'identidad_rechazada',
        'identidad_registro_aprobado',
        'identidad_registro_rechazado',
      });
    },
  );

  test('lo guardado antes del filtro deja de verse', () async {
    SharedPreferences.setMockInitialValues({
      'bandeja_notificaciones':
          '[{"id":"x","titulo":"Viaje","cuerpo":"c","tipo":"trip_status_change",'
          '"fecha":0},{"id":"p","titulo":"Soporte","cuerpo":"c","tipo":"soporte_chat",'
          '"fecha":0}]',
    });
    final bandeja = NotificationInboxService.instance;
    await bandeja.load();
    expect(bandeja.items.value.map((a) => a.id), ['p']);
  });
}
