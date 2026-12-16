import 'package:package_info_plus/package_info_plus.dart';

/// Datos de la app instalada.
class AppInfoService {
  Future<String> version() async => (await PackageInfo.fromPlatform()).version;
}
