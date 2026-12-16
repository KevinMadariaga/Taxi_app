/// Avisos que se pueden apagar en Ajustes → Notificaciones.
///
/// [key] es la clave de `SharedPreferences`: no cambia, o se pierde lo que
/// cada persona ya eligió.
enum NotificationTopic {
  clientTrips('settings_noti_viajes'),
  clientChat('settings_noti_chat'),
  clientSystem('settings_noti_sistema'),
  driverRequests('conductor_noti_solicitudes'),
  driverChat('conductor_noti_chat'),
  driverSystem('conductor_noti_sistema'),
  promos('settings_noti_promos');

  const NotificationTopic(this.key);

  final String key;
}
