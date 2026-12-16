import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/notification_settings/notification_settings_service.dart';
import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/utils/result.dart';

import 'notification_settings_repository.dart';

class NotificationSettingsRepositoryDevice
    implements NotificationSettingsRepository {
  NotificationSettingsRepositoryDevice({
    required NotificationSettingsService service,
  }) : _service = service;

  final NotificationSettingsService _service;

  @override
  Future<bool> hasPermission() => _orFalse(_service.hasPermission);

  @override
  Future<bool> requestPermission() => _orFalse(_service.requestPermission);

  Future<bool> _orFalse(Future<bool> Function() action) async {
    try {
      return await action();
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'notification_settings: permiso');
      return false;
    }
  }

  @override
  Future<bool> isEnabled(NotificationTopic topic) async {
    try {
      return await _service.read(topic.key) ?? true;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'notification_settings: leer');
      return true;
    }
  }

  @override
  Future<Result<void>> setEnabled(NotificationTopic topic, bool enabled) =>
      _guard(() async {
        await _service.write(topic.key, enabled);
        if (topic == NotificationTopic.promos) await _service.syncPromos();
      });

  @override
  Future<Result<void>> sendTest() => _guard(_service.showTest);

  Future<Result<void>> _guard(Future<void> Function() action) async {
    try {
      await action();
      return const Result.ok(null);
    } on Exception catch (e) {
      return Result.error(e);
    }
  }
}
