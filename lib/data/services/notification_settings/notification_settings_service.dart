import 'package:shared_preferences/shared_preferences.dart';
import 'package:taxi_app/data/services/permissions/permissions_service.dart';
import 'package:taxi_app/data/services/notifications/push_service.dart';
import 'package:taxi_app/data/services/notifications/local_notifications_service.dart';

/// Permiso de avisos y lo que cada persona eligió recibir en este teléfono.
class NotificationSettingsService {
  Future<bool> hasPermission() =>
      PermissionsService.hasNotificationPermission();

  Future<bool> requestPermission() =>
      PermissionsService.requestNotificationPermission();

  Future<bool?> read(String key) async =>
      (await SharedPreferences.getInstance()).getBool(key);

  Future<void> write(String key, bool value) async =>
      (await SharedPreferences.getInstance()).setBool(key, value);

  /// Suscribe o saca al teléfono de las promociones según lo que acaba
  /// de elegir.
  Future<void> syncPromos() => PushService.instance.syncPromos(changed: true);

  Future<void> showTest() =>
      LocalNotificationsService.instance.showNotification(
        title: 'Ride',
        body: 'Esta es una notificación de prueba.',
      );
}
