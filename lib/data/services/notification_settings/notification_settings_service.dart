import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/core/helpers/permisos_helper.dart';
import 'package:taxi_app/core/services/fcm_service.dart';
import 'package:taxi_app/core/services/notificacion_servicio.dart';

/// Permiso de avisos y lo que cada persona eligió recibir en este teléfono.
class NotificationSettingsService {
  Future<bool> hasPermission() => PermissionsHelper.hasNotificationPermission();

  Future<bool> requestPermission() =>
      PermissionsHelper.requestNotificationPermission();

  Future<bool?> read(String key) async =>
      (await SharedPreferences.getInstance()).getBool(key);

  Future<void> write(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(key, value);

  /// Suscribe o saca al teléfono de las promociones según lo guardado.
  Future<void> syncPromos() => FcmService.instance.sincronizarPromos();

  Future<void> showTest() => NotificacionesServicio.instance.showNotification(
    title: 'Ride',
    body: 'Esta es una notificación de prueba.',
  );
}
