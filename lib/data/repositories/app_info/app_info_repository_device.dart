import 'package:taxi_app/data/services/app_info/app_info_service.dart';

import 'app_info_repository.dart';

class AppInfoRepositoryDevice implements AppInfoRepository {
  AppInfoRepositoryDevice({required AppInfoService service})
    : _service = service;

  final AppInfoService _service;

  @override
  Future<String?> version() async {
    try {
      return await _service.version();
    } catch (_) {
      return null;
    }
  }
}
