import 'package:flutter_test/flutter_test.dart';
import 'package:new_version_plus/new_version_plus.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:taxi_app/data/repositories/app_update/app_update_repository_device.dart';
import 'package:taxi_app/data/services/app_update/app_update_service.dart';
import 'package:taxi_app/utils/result.dart';

/// La tienda responde [store], o falla si es `null`.
class _Store extends NewVersionPlus {
  _Store(this.store);

  final String? store;

  @override
  Future<VersionStatus?> getVersionStatus() async {
    if (store == null) throw Exception('sin red');
    return VersionStatus(
      localVersion: '0',
      storeVersion: store!,
      appStoreLink: 'https://play.google.com',
    );
  }
}

AppUpdateRepositoryDevice _repo({String? store, String? minimum}) =>
    AppUpdateRepositoryDevice(
      service: AppUpdateService(
        newVersion: _Store(store),
        packageInfoProvider: () async => PackageInfo(
          appName: 'Ride',
          packageName: 'com.taxiya.taxiapp',
          version: '1.0.13',
          buildNumber: '1',
        ),
        minimumRequiredVersionFetcher: () async => minimum,
      ),
    );

void main() {
  test('al día y la tienda respondió: Ok sin aviso', () async {
    expect((await _repo(store: '1.0.13').check() as Ok).value, isNull);
  });

  test('sin respuesta de la tienda: Error, para volver a revisar', () async {
    expect(await _repo().check(), isA<Error<Object?>>());
  });

  test('la obligatoria sale aunque la tienda no responda', () async {
    final result = await _repo(minimum: '1.0.14').check();
    expect((result as Ok).value?.isMandatory, isTrue);
  });
}
