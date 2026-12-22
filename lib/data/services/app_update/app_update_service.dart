import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:new_version_plus/new_version_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:taxi_app/core/utils/error_reporter.dart';
import 'package:taxi_app/domain/models/app_update.dart';

typedef MinimumRequiredVersionFetcher = Future<String?> Function();

/// ¿Hay una versión más nueva que la instalada? Mira la tienda y Remote
/// Config.
class AppUpdateService {
  AppUpdateService({
    required NewVersionPlus newVersion,
    required Future<PackageInfo> Function() packageInfoProvider,
    MinimumRequiredVersionFetcher? minimumRequiredVersionFetcher,
    MinimumRequiredVersionFetcher? latestVersionFetcher,
    MinimumRequiredVersionFetcher? titleFetcher,
    MinimumRequiredVersionFetcher? messageFetcher,
    String? androidId,
    String? iOSAppStoreId,
    Duration storeTimeout = const Duration(seconds: 4),
  }) : _newVersion = newVersion,
       _packageInfoProvider = packageInfoProvider,
       _minimumRequiredVersionFetcher = minimumRequiredVersionFetcher,
       _latestVersionFetcher = latestVersionFetcher,
       _titleFetcher = titleFetcher,
       _messageFetcher = messageFetcher,
       _androidId = androidId,
       _iOSAppStoreId = iOSAppStoreId,
       _storeTimeout = storeTimeout;

  factory AppUpdateService.production({
    String? androidId,
    String? iOSAppStoreId,
    MinimumRequiredVersionFetcher? minimumRequiredVersionFetcher,
    MinimumRequiredVersionFetcher? latestVersionFetcher,
    MinimumRequiredVersionFetcher? titleFetcher,
    MinimumRequiredVersionFetcher? messageFetcher,
  }) {
    return AppUpdateService(
      newVersion: NewVersionPlus(androidId: androidId, iOSId: iOSAppStoreId),
      packageInfoProvider: PackageInfo.fromPlatform,
      minimumRequiredVersionFetcher: minimumRequiredVersionFetcher,
      latestVersionFetcher: latestVersionFetcher,
      titleFetcher: titleFetcher,
      messageFetcher: messageFetcher,
      androidId: androidId,
      iOSAppStoreId: iOSAppStoreId,
    );
  }

  final NewVersionPlus _newVersion;
  final Future<PackageInfo> Function() _packageInfoProvider;
  final MinimumRequiredVersionFetcher? _minimumRequiredVersionFetcher;
  final MinimumRequiredVersionFetcher? _latestVersionFetcher;
  final MinimumRequiredVersionFetcher? _titleFetcher;
  final MinimumRequiredVersionFetcher? _messageFetcher;
  final String? _androidId;
  final String? _iOSAppStoreId;

  /// Solo la tienda tiene límite: la obligatoria la decide Remote Config, que
  /// con red lenta ya usa el valor guardado (spec 001 T22).
  final Duration _storeTimeout;

  /// La respuesta de la tienda, o `null` si no respondió a tiempo o falló
  /// (ej. app aún no publicada): se sigue con Remote Config.
  Future<VersionStatus?> _storeStatus() async {
    try {
      return await _newVersion.getVersionStatus().timeout(_storeTimeout);
    } catch (_) {
      return null;
    }
  }

  Future<AppUpdate> checkForUpdate() async {
    try {
      // A la vez que Remote Config: el splash no espera la suma de las dos.
      final store = _storeStatus();
      final packageInfo = await _packageInfoProvider();
      final installedVersion = packageInfo.version;

      final remote = await Future.wait([
        for (final fetch in [
          _minimumRequiredVersionFetcher,
          _latestVersionFetcher,
          _titleFetcher,
          _messageFetcher,
        ])
          fetch?.call() ?? Future<String?>.value(),
      ]);
      final [minimumRequiredVersion, latestVersion, title, message] = remote;

      final versionStatus = await store;
      final storeVersion = versionStatus?.storeVersion;
      final storeUrl = versionStatus?.appStoreLink;

      final hasStoreUpdate =
          storeVersion != null &&
          _isLowerVersion(installedVersion, storeVersion);

      final hasLatestUpdate =
          latestVersion != null &&
          latestVersion.trim().isNotEmpty &&
          _isLowerVersion(installedVersion, latestVersion);

      final isMandatory =
          minimumRequiredVersion != null &&
          minimumRequiredVersion.trim().isNotEmpty &&
          _isLowerVersion(installedVersion, minimumRequiredVersion);

      return AppUpdate(
        installedVersion: installedVersion,
        storeVersion: storeVersion ?? latestVersion,
        minimumRequiredVersion: minimumRequiredVersion,
        storeUrl: storeUrl ?? _fallbackStoreUrl(),
        hasUpdate: hasStoreUpdate || hasLatestUpdate || isMandatory,
        isMandatory: isMandatory,
        title: title,
        message: message,
        errorMessage: versionStatus == null ? 'La tienda no respondió' : null,
      );
    } catch (error) {
      final packageInfo = await _packageInfoProvider();
      return AppUpdate(
        installedVersion: packageInfo.version,
        hasUpdate: false,
        isMandatory: false,
        errorMessage: error.toString(),
      );
    }
  }

  Future<bool> openStore(AppUpdate result) async {
    final url = result.storeUrl ?? _fallbackStoreUrl();
    if (url == null || url.isEmpty) return false;

    final uri = Uri.tryParse(url);
    if (uri == null) return false;

    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// URL de tienda de respaldo construida a partir del id de la app, por si la
  /// detección automática de la tienda no devuelve enlace.
  String? _fallbackStoreUrl() {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final id = _iOSAppStoreId;
        if (id != null && id.isNotEmpty) {
          return 'https://apps.apple.com/app/id$id';
        }
        return null;
      }
      if (defaultTargetPlatform == TargetPlatform.android) {
        final id = _androidId;
        if (id != null && id.isNotEmpty) {
          return 'https://play.google.com/store/apps/details?id=$id';
        }
      }
    } catch (e, st) {
      ErrorReporter.report(e, st, reason: 'update_service');
    }
    return null;
  }

  bool _isLowerVersion(String currentVersion, String targetVersion) {
    final current = _toComparableParts(currentVersion);
    final target = _toComparableParts(targetVersion);
    final maxLength = current.length > target.length
        ? current.length
        : target.length;

    for (var i = 0; i < maxLength; i++) {
      final currentPart = i < current.length ? current[i] : 0;
      final targetPart = i < target.length ? target[i] : 0;
      if (currentPart < targetPart) return true;
      if (currentPart > targetPart) return false;
    }

    return false;
  }

  List<int> _toComparableParts(String version) {
    final normalized = version.split('+').first;
    return normalized
        .split(RegExp(r'[^0-9]+'))
        .where((part) => part.isNotEmpty)
        .map((part) => int.tryParse(part) ?? 0)
        .toList();
  }
}
