import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/utils/result.dart';

/// [NotificationSettingsRepository] en memoria.
class FakeNotificationSettingsRepository
    implements NotificationSettingsRepository {
  bool permission = true;

  /// Respuesta al pedir el permiso.
  bool grantOnRequest = true;
  final disabled = <NotificationTopic>{};
  int testsSent = 0;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async => permission = grantOnRequest;

  @override
  Future<bool> isEnabled(NotificationTopic topic) async =>
      !disabled.contains(topic);

  @override
  Future<Result<void>> setEnabled(NotificationTopic topic, bool enabled) async {
    enabled ? disabled.remove(topic) : disabled.add(topic);
    return const Result.ok(null);
  }

  @override
  Future<Result<void>> sendTest() async {
    testsSent++;
    return const Result.ok(null);
  }
}
