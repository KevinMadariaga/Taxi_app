import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/data/services/external/external_app_service.dart';
import 'package:taxi_app/domain/models/coordinates.dart';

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

  @override
  Future<bool> openLink(Uri link) async {
    try {
      return await _service.open(link);
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'external_apps_repository_device');
      return false;
    }
  }

  @override
  Future<bool> dial(String number) async {
    try {
      // Sin `canOpen` antes: en algunos Android responde que no y sí marca.
      return await _service.open(Uri.parse('tel:$number'));
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'external_apps_repository_device');
      return false;
    }
  }

  @override
  Future<bool> openNavigation(Coordinates destination) async {
    final to = '${destination.latitude},${destination.longitude}';
    try {
      final app = Uri.parse('google.navigation:q=$to&mode=d');
      if (await _service.canOpen(app)) return await _service.open(app);
      return await _service.open(
        Uri.parse(
          'https://www.google.com/maps/dir/?api=1&destination=$to'
          '&travelmode=driving',
        ),
      );
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'external_apps_repository_device');
      return false;
    }
  }
}
