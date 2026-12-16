import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/utils/result.dart';

/// Permiso de avisos y qué avisos quiere recibir la persona en este teléfono.
abstract class NotificationSettingsRepository {
  Future<bool> hasPermission();

  /// `true` si quedó concedido.
  Future<bool> requestPermission();

  /// Todos vienen encendidos hasta que se apagan.
  Future<bool> isEnabled(NotificationTopic topic);

  Future<Result<void>> setEnabled(NotificationTopic topic, bool enabled);

  Future<Result<void>> sendTest();
}
