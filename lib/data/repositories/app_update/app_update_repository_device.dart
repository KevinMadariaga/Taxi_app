import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/app_update/app_update_service.dart';
import 'package:taxi_app/domain/models/app_update.dart';

import 'app_update_repository.dart';

class AppUpdateRepositoryDevice implements AppUpdateRepository {
  AppUpdateRepositoryDevice({required AppUpdateService service})
    : _service = service;

  final AppUpdateService _service;

  @override
  Future<AppUpdate?> check() async {
    try {
      final update = await _service.checkForUpdate();
      return update.hasUpdate ? update : null;
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'app_update: revisar');
      return null;
    }
  }

  @override
  Future<bool> openStore(AppUpdate update) async {
    try {
      return await _service.openStore(update);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'app_update: tienda');
      return false;
    }
  }
}
