import 'package:flutter/foundation.dart';
import 'package:taxi_app/data/repositories/notification_settings/notification_settings_repository.dart';
import 'package:taxi_app/domain/models/notification_topic.dart';
import 'package:taxi_app/utils/command.dart';
import 'package:taxi_app/utils/result.dart';

class NotificationsViewModel extends ChangeNotifier {
  NotificationsViewModel({
    required bool isDriver,
    required NotificationSettingsRepository settings,
  }) : topics = isDriver ? _driverTopics : _clientTopics,
       _settings = settings {
    load = Command0(_load)..addListener(_notify);
    sendTest = Command0(_settings.sendTest)..addListener(_notify);
    load.execute();
  }

  static const _clientTopics = [
    NotificationTopic.clientTrips,
    NotificationTopic.clientChat,
    NotificationTopic.promos,
    NotificationTopic.clientSystem,
  ];
  static const _driverTopics = [
    NotificationTopic.driverRequests,
    NotificationTopic.driverChat,
    NotificationTopic.promos,
    NotificationTopic.driverSystem,
  ];

  final List<NotificationTopic> topics;
  final NotificationSettingsRepository _settings;

  late final Command0<void> load;
  late final Command0<void> sendTest;

  bool _hasPermission = false;
  bool get hasPermission => _hasPermission;

  final _enabled = <NotificationTopic, bool>{};
  bool isEnabled(NotificationTopic topic) => _enabled[topic] ?? true;

  Future<Result<void>> _load() async {
    _hasPermission = await _settings.hasPermission();
    for (final topic in topics) {
      _enabled[topic] = await _settings.isEnabled(topic);
    }
    return const Result.ok(null);
  }

  /// Si no se pudo guardar, el interruptor vuelve a como estaba.
  Future<Result<void>> toggle(NotificationTopic topic) async {
    final next = !isEnabled(topic);
    _enabled[topic] = next;
    _notify();
    final result = await _settings.setEnabled(topic, next);
    if (result is Error) {
      _enabled[topic] = !next;
      _notify();
    }
    return result;
  }

  Future<bool> requestPermission() async {
    _hasPermission = await _settings.requestPermission();
    _notify();
    return _hasPermission;
  }

  bool _disposed = false;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    load.removeListener(_notify);
    sendTest.removeListener(_notify);
    super.dispose();
  }
}
