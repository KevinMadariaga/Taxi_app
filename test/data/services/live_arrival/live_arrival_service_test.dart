import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_activities/live_activities.dart';
import 'package:live_activities/models/activity_update.dart';
import 'package:live_activities/models/alert_config.dart';
import 'package:taxi_app/data/services/live_arrival/live_arrival_service.dart';

class _Plugin extends Fake implements LiveActivities {
  int created = 0;
  String? alive;

  @override
  Future<void> init({
    required String appGroupId,
    String? urlScheme,
    bool requestAndroidNotificationPermission = true,
  }) async {}

  @override
  Future<bool> areActivitiesSupported() async => true;

  @override
  Future<bool> areActivitiesEnabled() async => true;

  @override
  Stream<ActivityUpdate> get activityUpdateStream => const Stream.empty();

  @override
  Future<void> endAllActivities() async => alive = null;

  @override
  Future<String?> createActivity(
    String activityId,
    Map<String, dynamic> data, {
    String? activityTag,
    bool removeWhenAppIsKilled = false,
    bool iOSEnableRemoteUpdates = true,
    Duration? staleIn,
  }) async => alive = 'a${++created}';

  @override
  Future<void> updateActivity(
    String activityId,
    Map<String, dynamic> data, {
    String? activityTag,
    AlertConfig? alertConfig,
  }) async {
    if (activityId != alive) throw Exception('Activity not found');
  }
}

void main() {
  testWidgets('si la tarjeta se cerró, se crea otra al volver a la app', (
    tester,
  ) async {
    final plugin = _Plugin();
    final service = LiveArrivalService.forTest(plugin);
    Future<bool> show() =>
        service.show(tripId: 'v1', title: 't', body: 'b', progress: 0.5);
    void lifecycle(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);

    lifecycle(AppLifecycleState.resumed);
    expect(await show(), isTrue);
    expect(await show(), isTrue);
    expect(plugin.created, 1);

    // Un push la cerró con el teléfono bloqueado: iOS no deja crear otra.
    plugin.alive = null;
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      lifecycle(s);
    }
    expect(await show(), isFalse);
    expect(plugin.created, 1);

    for (final s in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      lifecycle(s);
    }
    expect(await show(), isTrue);
    expect(plugin.created, 2);
  });
}
