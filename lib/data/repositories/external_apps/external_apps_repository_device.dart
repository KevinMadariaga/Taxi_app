import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/external/external_app_service.dart';

import 'external_apps_repository.dart';

class ExternalAppsRepositoryDevice implements ExternalAppsRepository {
  ExternalAppsRepositoryDevice({required ExternalAppService service})
    : _service = service;

  final ExternalAppService _service;

  @override
  Future<bool> openWhatsApp({
    required String phone,
    required String message,
  }) async {
    try {
      return await _service.open(
        Uri.parse('https://wa.me/$phone?text=${Uri.encodeComponent(message)}'),
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'external_apps_repository_device');
      return false;
    }
  }
}
