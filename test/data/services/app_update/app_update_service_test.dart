// Tests de AppUpdateService — el chequeo de "hay una versión nueva" que corre
// en frío (splash_screen.dart) y al volver de background (app_update_gate.dart).
//
// Sin esto, cero cobertura protegía la comparación de versiones ni el
// branching mandatory/opcional: un cambio futuro podía romper silenciosamente
// el aviso de actualización y nadie se enteraría hasta producción.
//
// Patrón: fakes por subclassing, sin mockito/mocktail (mismo criterio que
// buscando_taxi_viewmodel_test.dart) — `NewVersionPlus.getVersionStatus()` no
// es final ni la clase está sellada, así que se puede overridear para
// devolver un `VersionStatus` fijo sin HTTP real. `packageInfoProvider` y los
// fetchers de Remote Config ya son funciones inyectadas en el constructor de
// `AppUpdateService`, no hace falta fake para esos.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:new_version_plus/new_version_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:taxi_app/data/services/app_update/app_update_service.dart';

/// Devuelve un [VersionStatus] fijo (o null) sin pegarle a la tienda real.
class _FakeNewVersionPlus extends NewVersionPlus {
  _FakeNewVersionPlus({
    this.status,
    this.shouldThrow = false,
    this.hangs = false,
  });

  final VersionStatus? status;
  final bool shouldThrow;

  /// Red lenta: la tienda no responde nunca.
  final bool hangs;

  @override
  Future<VersionStatus?> getVersionStatus() async {
    if (hangs) return Completer<VersionStatus?>().future;
    if (shouldThrow) throw Exception('tienda no accesible');
    return status;
  }
}

PackageInfo _packageInfo(String version, {String buildNumber = '1'}) {
  return PackageInfo(
    appName: 'Ride',
    packageName: 'com.taxiya.taxiapp',
    version: version,
    buildNumber: buildNumber,
  );
}

VersionStatus _storeStatus(String storeVersion, {String? appStoreLink}) {
  return VersionStatus(
    localVersion: '0',
    storeVersion: storeVersion,
    appStoreLink:
        appStoreLink ??
        'https://play.google.com/store/apps/details?id=com.taxiya.taxiapp',
  );
}

AppUpdateService _buildService({
  required String installedVersion,
  VersionStatus? storeStatus,
  bool storeThrows = false,
  bool storeHangs = false,
  String? minimumRequiredVersion,
  String? latestVersion,
  String? title,
  String? message,
  String? androidId,
  String? iOSAppStoreId,
}) {
  return AppUpdateService(
    newVersion: _FakeNewVersionPlus(
      status: storeStatus,
      shouldThrow: storeThrows,
      hangs: storeHangs,
    ),
    packageInfoProvider: () async => _packageInfo(installedVersion),
    minimumRequiredVersionFetcher: minimumRequiredVersion == null
        ? null
        : () async => minimumRequiredVersion,
    latestVersionFetcher: latestVersion == null
        ? null
        : () async => latestVersion,
    titleFetcher: title == null ? null : () async => title,
    messageFetcher: message == null ? null : () async => message,
    androidId: androidId,
    iOSAppStoreId: iOSAppStoreId,
    storeTimeout: const Duration(milliseconds: 50),
  );
}

void main() {
  group('AppUpdateService.checkForUpdate', () {
    test('sin actualización disponible cuando todo coincide', () async {
      final service = _buildService(
        installedVersion: '1.0.7',
        storeStatus: _storeStatus('1.0.7'),
        latestVersion: '1.0.7',
      );

      final result = await service.checkForUpdate();

      expect(result.hasUpdate, isFalse);
      expect(result.isMandatory, isFalse);
      expect(result.canSkip, isFalse);
    });

    test('actualización opcional detectada solo por la tienda', () async {
      final service = _buildService(
        installedVersion: '1.0.7',
        storeStatus: _storeStatus('1.0.8'),
      );

      final result = await service.checkForUpdate();

      expect(result.hasUpdate, isTrue);
      expect(result.isMandatory, isFalse);
      expect(result.canSkip, isTrue);
      expect(result.storeVersion, '1.0.8');
    });

    test(
      'actualización opcional detectada solo por latest_version de Remote Config',
      () async {
        final service = _buildService(
          installedVersion: '1.0.7',
          storeStatus: null,
          latestVersion: '1.0.8',
        );

        final result = await service.checkForUpdate();

        expect(result.hasUpdate, isTrue);
        expect(result.isMandatory, isFalse);
        expect(result.canSkip, isTrue);
      },
    );

    test(
      'actualización obligatoria por minimum_required_version, con datos de tienda presentes',
      () async {
        final service = _buildService(
          installedVersion: '1.0.5',
          storeStatus: _storeStatus('1.0.8'),
          minimumRequiredVersion: '1.0.7',
        );

        final result = await service.checkForUpdate();

        expect(result.hasUpdate, isTrue);
        expect(result.isMandatory, isTrue);
        expect(result.canSkip, isFalse);
      },
    );

    test(
      'actualización obligatoria por minimum_required_version, sin datos de tienda',
      () async {
        final service = _buildService(
          installedVersion: '1.0.5',
          storeStatus: null,
          minimumRequiredVersion: '1.0.7',
        );

        final result = await service.checkForUpdate();

        expect(result.hasUpdate, isTrue);
        expect(result.isMandatory, isTrue);
        expect(result.canSkip, isFalse);
      },
    );

    test(
      'compara versiones por partes numéricas: 1.0.10 en tienda es mayor que 1.0.9 instalada',
      () async {
        final service = _buildService(
          installedVersion: '1.0.9',
          storeStatus: _storeStatus('1.0.10'),
        );

        final result = await service.checkForUpdate();

        expect(result.hasUpdate, isTrue);
        expect(result.canSkip, isTrue);
      },
    );

    test('el build number (+62) no afecta la comparación', () async {
      final service = _buildService(
        installedVersion: '1.0.7+62',
        storeStatus: _storeStatus('1.0.7'),
        latestVersion: '1.0.7',
      );

      final result = await service.checkForUpdate();

      expect(result.hasUpdate, isFalse);
    });

    test(
      'si falla el fetch de la tienda, sigue funcionando con Remote Config solo',
      () async {
        final service = _buildService(
          installedVersion: '1.0.7',
          storeStatus: null,
          storeThrows: true,
          latestVersion: '1.0.8',
        );

        final result = await service.checkForUpdate();

        expect(result.hasUpdate, isTrue);
        expect(result.isMandatory, isFalse);
      },
    );

    test(
      'URL de fallback a la tienda: Android, cuando la tienda no devuelve link',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final service = _buildService(
          installedVersion: '1.0.7',
          storeStatus: null,
          storeThrows: true,
          latestVersion: '1.0.8',
          androidId: 'com.taxiya.taxiapp',
        );

        final result = await service.checkForUpdate();

        expect(
          result.storeUrl,
          'https://play.google.com/store/apps/details?id=com.taxiya.taxiapp',
        );
      },
    );

    test(
      'URL de fallback a la tienda: iOS, cuando la tienda no devuelve link',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);

        final service = _buildService(
          installedVersion: '1.0.7',
          storeStatus: null,
          storeThrows: true,
          latestVersion: '1.0.8',
          iOSAppStoreId: '6761427773',
        );

        final result = await service.checkForUpdate();

        expect(result.storeUrl, 'https://apps.apple.com/app/id6761427773');
      },
    );

    test('lleva el título y el texto de Remote Config', () async {
      final service = _buildService(
        installedVersion: '1.0.13',
        storeStatus: _storeStatus('1.0.14'),
        title: 'Nueva Ride',
        message: 'Con mejoras.',
      );

      final result = await service.checkForUpdate();

      expect(result.title, 'Nueva Ride');
      expect(result.message, 'Con mejoras.');
    });

    test('sin las claves, los textos por defecto', () async {
      final service = _buildService(
        installedVersion: '1.0.13',
        storeStatus: _storeStatus('1.0.14'),
      );

      final result = await service.checkForUpdate();

      expect(result.title, 'Hay una nueva versión de Ride');
      expect(result.versionLine, 'Versión 1.0.14 · Tu versión 1.0.13');
    });
  });

  group('con red lenta (T22)', () {
    test('la tienda no responde: la obligatoria sale igual', () async {
      final service = _buildService(
        installedVersion: '1.0.13',
        storeHangs: true,
        minimumRequiredVersion: '1.0.14',
        latestVersion: '1.0.14',
      );

      final result = await service.checkForUpdate().timeout(
        const Duration(seconds: 1),
      );

      expect(result.isMandatory, isTrue);
      expect(result.storeVersion, '1.0.14', reason: 'cae a latest_version');
    });

    test('sin respuesta de la tienda queda anotado', () async {
      final service = _buildService(
        installedVersion: '1.0.13',
        storeHangs: true,
      );

      final result = await service.checkForUpdate();

      expect(result.hasUpdate, isFalse);
      expect(result.errorMessage, isNotNull);
    });

    test('con la tienda al día no hay error', () async {
      final service = _buildService(
        installedVersion: '1.0.13',
        storeStatus: _storeStatus('1.0.13'),
      );

      expect((await service.checkForUpdate()).errorMessage, isNull);
    });
  });
}
